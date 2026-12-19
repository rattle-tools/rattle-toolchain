# Contributing

Thanks for helping. This repository only packages Rattle; language/compiler changes belong
upstream (https://github.com/anthropics/rattle, which is not accepting contributions).

## Ground rules
- Never disable or weaken proof checking to make a test pass. Negative tests must fail for the
  intended proof obligation (see `tests/verification/negative.sh`).
- Do not commit binaries, upstream sources, build caches or credentials.
- Do not invent compiler flags or commands; check them against the pinned upstream source.
- Keep claims honest: say what was tested and what was not.

## Workflow
1. Fork and branch from `main`.
2. `make lint` and, with the archive built, `make package image test`.
3. Update `CHANGELOG.md` for user-visible changes. Open a PR using the template.

Shell scripts must pass `shellcheck`; the Dockerfile must pass `hadolint`.
By contributing you agree your work is licensed under Apache-2.0.
