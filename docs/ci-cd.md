# CI/CD

## This repository
`ci.yml` (push, PR): lint (shellcheck, hadolint, actionlint), image build from the verified release
archive and the full test set, Trivy scan. It uses a read-only token and no secrets, so fork PRs are
safe; no Bazel/proof cache is shared. It does not bootstrap the compiler.
`release.yml` (tag `vX.Y.Z`): validates the tag against `VERSION`, verifies the archive checksum
against `RELEASES.sha256`, tests, then publishes to GHCR and Docker Hub with SBOM and provenance
inside the protected `release` environment. Existing version tags are never overwritten.
Status: written and YAML-parsed; not yet executed on GitHub.

## GitHub (consumers)
Use `rattle-tools/setup-rattle@v1`; see `integrations/github/example-workflow.yml`.

## GitLab
```yaml
include:
  - remote: 'https://raw.githubusercontent.com/rattle-tools/rattle-toolchain/main/integrations/gitlab/rattle.gitlab-ci.yml'
variables:
  RATTLE_TARGETS: "//..."
```
Jobs: `rattle:compile`, `rattle:verify`, `rattle:test`, optional `rattle:package` (`RATTLE_PACKAGE=1`).
Validation: `tests/ci/gitlab-local.sh` extracts the template's commands and runs them in the public
0.1.0 image against `examples/formal-verification` (`//verified`). This is a local emulation; no
GitLab pipeline has been run. Do not share caches between trusted and untrusted pipelines.

## Jenkins
`integrations/jenkins/Jenkinsfile` is a declarative pipeline: configure toolchain, build and verify
proofs (a Rattle build succeeds only if every proof is discharged; `--unproved` is never used),
test, optional package. Parameters: `RATTLE_IMAGE`, `RATTLE_TARGETS`, `DISK_CACHE`, `PACKAGE`.
It needs the Docker Pipeline plugin and an agent with Docker on linux/amd64 with AVX2.
Validation: `tests/ci/jenkins/run.sh` lints the file with Jenkins' Declarative linter and runs it
on a throwaway Jenkins controller in Docker against the public 0.1.0 image. It has not run on a
production Jenkins installation.
