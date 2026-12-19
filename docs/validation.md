# Validation record

What was actually run, where, and what happened. Dated 2026-12-19. Host: WSL2 Ubuntu 24.04, 16 cores,
Docker 28. "GitHub runner" means a GitHub-hosted `ubuntu-24.04` runner. Nothing here is a claim
about other environments.

| # | What | Where | Result |
|---|---|---|---|
| 1 | Archive install without Docker: download v0.1.0 from the release, verify SHA-256 against `RELEASES.sha256`, `SHA256SUMS`, build hello-world | bare WSL host, Bazel 9.3.1, gcc 13.3 | pass (59 actions) |
| 2 | Positive proof (`//verified`) after #1 | same | pass |
| 3 | Negative proof (`//rejected`) after #1 | same | fails on `goal overflow_add-result` as intended |
| 4 | Anonymous pull (empty Docker config) of `ghcr.io/rattle-tools/rattle:0.1.0`, `docker.io/istra23/rattle:0.1.0`, `docker.io/istra23/rattle:latest`; run positive and negative proofs and hello-world in each | WSL host | all three resolve to `sha256:ff09f509…`; positive pass, negative fails on the intended goal, hello-world prints `Hello from Rattle` (hello-world not re-checked for `latest`; same digest) |
| 5 | Independent consumer repository `istraCipri/rattle-consumer-test` using only `rattle-tools/setup-rattle@v1` (Marketplace tag): hello, positive, negative | GitHub runner | pass (all three jobs) |
| 6 | `setup-rattle` repo tests: consumer build, checksum rejection, Windows and macOS rejection | GitHub runner | pass on `main` and on the v1.0.2 pull request |
| 7 | Toolchain repo CI on `main`: lint, Trivy, image built from the release archive, smoke + hello + positive + negative | GitHub runner | pass |
| 8 | Jenkinsfile: Declarative linter, then a real run on a Jenkins LTS controller in Docker with the Docker Pipeline plugin, `docker` agent = public image, project from a local git repo | WSL host (`tests/ci/jenkins/run.sh`) | linter pass; pipeline pass on a fresh controller (stages: Configure toolchain, Build and verify proofs with 69 Bazel actions, Test, Package skipped) |
| 9 | GitLab template jobs (compile, verify) | commands extracted from the template and run in the public 0.1.0 image on the WSL host | pass. **Not a GitLab pipeline run**: no GitLab runner or project was available |
| 10 | Dev Container: `devcontainer up` with the official `@devcontainers/cli` 0.75.0 (runs `devcontainer.json` and `postCreateCommand`), then hello-world build and run inside | WSL host, Docker | pass. **Not opened in the VS Code Dev Containers UI** |
| 11 | Rattle VS Code extension (separate repo): unit tests, bundle activation, five tests in a real VS Code 1.151.1 | Docker + xvfb | pass |

## Findings fixed during validation
- Jenkinsfile: on a job's first build the declared parameters are not exported to the shell, so `set -u` aborted it (found only by running on a fresh controller; fixed with defaults).
- Jenkinsfile: `\;` is an invalid escape in a Groovy `'''` string (caught by the Declarative linter).
- Jenkinsfile: setting `HOME` inside the workspace put Bazel's repo cache inside the main repo, which Bazel rejects. The same flaw had been in the GitLab template and was fixed earlier.
- Jenkinsfile: duplicated compile and verify stages merged. Bazel reports "No test targets" as exit code 4; the Test stage tolerates only that code.
- Dependabot PRs failed because they were created before CI fixes landed on `main` (actionlint, wrong trivy-action tag, cache-key bug in setup-rattle). They were then closed; the version bumps were not applied (see security-review.md).

## Not validated
- A real GitLab pipeline; the VS Code Dev Containers UI (the spec was run with the CLI); Jenkins on a hosted or multi-node installation.
- Any platform except Linux x86-64 with AVX2.
- Reproduction of the compiler binary from source on another host by us. Third parties report matching hashes in anthropics/rattle#13; we did not check their builds.
- Proofs of Rattle programs beyond the two tiny crates used here.

## Source and bootstrap provenance
- The compiler was bootstrapped on 2026-12-19 from a clean clone at `3237c1496bb7566637d2bacf51c67d8c984d4e56` with the unchanged `./bootstrap.sh` (log: stages 4 and 5 equal; SHA-256 `f33002fb...47e0`). Host: AMD Ryzen 7 9800X3D (16 threads), Ubuntu 24.04.1 on WSL2, 24 GB RAM limit, 32 GB swap; 1 h 50 min.
- The `upstream/` tree used to build the archive is identical to that clone (`diff -rq`, apart from a generated `MODULE.bazel.lock`).
- Not verified by us: the same-hash reports from other people in anthropics/rattle#13.
