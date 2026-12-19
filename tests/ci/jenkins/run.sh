#!/usr/bin/env bash
# Runs integrations/jenkins/Jenkinsfile on a throwaway Jenkins controller in Docker, against a small
# project (hello-world + the verified crate) in a local git repo. The controller uses the host Docker
# socket so the pipeline's `docker` agent can start the public Rattle image.
# This validates the Jenkinsfile with the Declarative linter and a real run; it is not a hosted CI.
# Usage: tests/ci/jenkins/run.sh      Requires Docker; takes about 5 minutes. Uses port 18080.
set -euo pipefail
root=$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)
work=$(mktemp -d)                      # must be the same path inside and outside the controller
trap 'docker rm -f jenkins-rattle-test >/dev/null 2>&1 || true; docker run --rm -v "$work":/w alpine rm -rf /w/home /w/project 2>/dev/null; rm -rf "$work"' EXIT
mkdir -p "$work/home" "$work/project"
cp -R "$root/examples/hello-world/." "$work/project/"
cp -R "$root/examples/formal-verification/verified" "$work/project/verified"
cp "$root/integrations/jenkins/Jenkinsfile" "$work/project/"
(cd "$work/project" && git init -q -b main && git add -A && git -c user.name=t -c user.email=t@t commit -q -m init)
docker build -q -t jenkins-rattle-test "$root/tests/ci/jenkins" >/dev/null
docker run -d --name jenkins-rattle-test --user root -p 18080:8080 \
  -v /var/run/docker.sock:/var/run/docker.sock -v "$work/home":"$work/home" -v "$work/project":"$work/project":ro \
  -e JENKINS_HOME="$work/home" \
  -e JAVA_OPTS="-Djenkins.install.runSetupWizard=false -Dhudson.plugins.git.GitSCM.ALLOW_LOCAL_CHECKOUT=true" \
  jenkins-rattle-test >/dev/null
until curl -fs -o /dev/null localhost:18080/login; do sleep 3; done
docker exec jenkins-rattle-test git config --global --add safe.directory '*'
J=localhost:18080; jar=$(mktemp)
crumb() { curl -s -c "$jar" -b "$jar" $J/crumbIssuer/api/json | python3 -c "import sys,json;d=json.load(sys.stdin);print(d['crumbRequestField']+':'+d['crumb'])"; }
echo "== declarative linter"
lint=$(curl -s -b "$jar" -H "$(crumb)" -X POST -F "jenkinsfile=<$work/project/Jenkinsfile" $J/pipeline-model-converter/validate)
echo "$lint"
grep -q "successfully validated" <<<"$lint"
cat > "$work/job.xml" <<XML
<flow-definition plugin="workflow-job"><definition class="org.jenkinsci.plugins.workflow.cps.CpsScmFlowDefinition" plugin="workflow-cps">
<scm class="hudson.plugins.git.GitSCM" plugin="git"><configVersion>2</configVersion>
<userRemoteConfigs><hudson.plugins.git.UserRemoteConfig><url>$work/project</url></hudson.plugins.git.UserRemoteConfig></userRemoteConfigs>
<branches><hudson.plugins.git.BranchSpec><name>*/main</name></hudson.plugins.git.BranchSpec></branches></scm>
<scriptPath>Jenkinsfile</scriptPath><lightweight>false</lightweight></definition></flow-definition>
XML
curl -s -b "$jar" -H "$(crumb)" -H "Content-Type: application/xml" -X POST "$J/createItem?name=rattle" --data-binary @"$work/job.xml" -o /dev/null
curl -s -b "$jar" -H "$(crumb)" -X POST $J/job/rattle/build -o /dev/null
echo "== running pipeline"
until [ "$(curl -s $J/job/rattle/1/api/json 2>/dev/null | python3 -c "import sys,json;print(json.load(sys.stdin)['building'])" 2>/dev/null)" = False ]; do sleep 15; done
result=$(curl -s $J/job/rattle/1/api/json | python3 -c "import sys,json;print(json.load(sys.stdin)['result'])")
console=$(curl -s $J/job/rattle/1/consoleText)
grep -E "\{ \(|Build completed|ERROR" <<<"$console" | cut -c1-160 || true
if [ "$result" != SUCCESS ]; then echo "---- console tail"; tail -60 <<<"$console" | cut -c1-200; fi
echo "Jenkins result: $result"; [ "$result" = SUCCESS ]
