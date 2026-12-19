#!/usr/bin/env bash
# LOCAL EMULATION of the GitLab template: extracts the before_script/script lines of the
# compile and verify jobs and runs them, in order, in the public image against an example project.
# This is not a GitLab pipeline run; it checks that the commands in the template work.
# Usage: tests/ci/gitlab-local.sh [IMAGE] [EXAMPLE_DIR]
set -euo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
image=${1:-ghcr.io/rattle-tools/rattle:0.1.0}
example=${2:-$root/examples/formal-verification}
python3 - "$root/integrations/gitlab/rattle.gitlab-ci.yml" > /tmp/gitlab-jobs.sh <<'PY'
import sys, yaml
d = yaml.safe_load(open(sys.argv[1]))
base = d[".rattle"]
env = dict(d["variables"]); env.update(base.get("variables", {}))
env["RATTLE_TARGETS"] = env["RATTLE_VERIFY_TARGETS"] = "//verified"
print("set -euo pipefail")
print('export CI_PROJECT_DIR="$PWD" CI_COMMIT_REF_SLUG=local')
for k, v in env.items():
    if k == "BAZEL_STARTUP": continue
    print(f'export {k}="{v}"')
for job in ("rattle:compile", "rattle:verify"):
    print(f'echo "== job {job}"')
    for line in base["before_script"] + d[job]["script"]:
        print(line)
PY
docker run --rm -v "$example":/src:ro -v /tmp/gitlab-jobs.sh:/jobs.sh:ro "$image" \
  bash -c 'cp -r /src /project && cd /project && bash /jobs.sh 2>&1 | grep -E "^==|Build completed|ERROR|rror" ; echo "emulated jobs exit: ${PIPESTATUS[0]}"'
