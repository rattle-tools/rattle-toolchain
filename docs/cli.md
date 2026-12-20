# `rattle-run`, `rattle-build`, `rattle-check`

Three small commands, one implementation (`docker/cli/rattle-cli.sh`, POSIX `sh`). They ship in every image and in the toolchain
archive (0.2.0 and later). They add no compiler features: each mode is a documented use of the upstream compiler or of upstream's
Bazel rules, and nothing else is passed to it.

```sh
rattle-run hello.rs                 # build and run (default mode depends on the image, see below)
rattle-build hello.rs -o hello      # build an executable
rattle-check hello.rs               # check, produce nothing
rattle-run --proved hello.rs        # verify every proof obligation first (full and dev images)
rattle-run --release hello.rs       # optimized build (the compiler's -O3)
rattle-run .                        # a crate folder: ./src/main.rt (or .rs)
rattle-run hello.rs -- arg1 arg2    # arguments after -- go to the program
```

## Compilation is not verification
This is the most important thing to understand, and the commands say it every time:

| Mode | What it does | What you can conclude |
|---|---|---|
| **unproved** | `rattle build --unproved` (check: `rattle mir`) against the prebuilt standard library. Parses, resolves, type-checks. Takes a fraction of a second. | The program is well-formed. **No proof was checked**, so no theorem covers it. The compiler itself prints `note: this build checks no proof, so no theorem covers it`. |
| **proved** | Bazel with upstream's `rattle_binary` / `rattle_library` rules in a generated workspace. Every proof obligation must be discharged, or the build fails. | The program satisfies its contracts, under the assumptions in upstream's threat model (not audited; the compiler binary itself is not verified). |

Defaults, per image variant: **slim: unproved (it cannot do anything else). full: proved. dev: unproved** (its proof cache starts cold, so a
proved build is slow the first time; pass `--proved` when you want it). The mode is printed on every run. `--proved` in the slim
image is an error (exit 2) that points to the full image. The commands never fall back from proved to unproved.

## Inputs
| Input | Meaning |
|---|---|
| `FILE.rt` / `FILE.rs` | a single source file. `.rs` is the Rust dialect (a `#![dialect(Rust)]` attribute is rejected in a `.rs` file by upstream). |
| `DIR` | a crate: `DIR/src/main.rt` or `main.rs` (an executable), or `src/lib.rt` / `lib.rs` (a library, check only). `specs/`, `proofs/`, `lemmas/` are used by proved builds. Extra modules (`mod x;`) in other files work. The crate name is the folder's name; target-specific proofs refer to it. |
| `DIR` with `MODULE.bazel` | a Bazel project. Proved builds only: `rattle-check --proved --target //pkg:name DIR`. |

## Options
`--proved`, `--unproved`, `--release`, `--name NAME`, `--axiom NAME` (proved; repeatable), `--target LABEL`, `-o/--output FILE`
(run and build), `-q/--quiet`, `-h/--help`, `--version`. `rattle-build` and `rattle-check` accept options before or after the input;
`rattle-run` treats everything after the input as the program's arguments.

`--version` reports the toolchain release, the image variant, the upstream commit and the compiler's SHA-256. The upstream compiler has no
`--version` flag of its own.

## Exit status
`0` success. `1` the build, check or proof failed (the compiler's own messages are shown). `2` usage or environment error
(unknown option, missing file, `--proved` without Bazel, unwritable output directory). For `rattle-run`, once the build succeeded the
status is **the program's own**, which can also be 1 or 2; use `rattle-build` followed by running the file if you need to tell them apart.

## Files, ownership, permissions
- Nothing is written next to your sources except what you ask for with `-o` (or `rattle-build`'s default `./NAME`). Proved builds of a single file or a crate folder copy it into a temporary workspace, so
  there are no `bazel-*` links in your folder. A Bazel project (a folder with `MODULE.bazel`) is built in place, so Bazel leaves its usual `bazel-*` links there.
- The images run as a non-root user (slim: `rattle` uid 1000; full: `ubuntu` uid 1000). If the mounted folder belongs to another user, use
  `docker run --user "$(id -u):$(id -g)" ...`; otherwise the command stops with a message that says so.
- If you start the container as root (`--user 0`), produced files are handed to the owner of the output directory.
- Paths with spaces are supported.

## What is run underneath
Unproved build: `rattle build --unproved [-O3] --crate-name NAME --output OUT --library-crates core,os,access,heap,global,alloc,std core=...rti ... NAME=ROOT,core,std`.
Unproved check: `rattle mir --crate-name NAME --output TMP --library-crates ... --interface ...rti ... ROOT` (checks function bodies, links nothing).
Proved: `bazel build //:NAME` in a generated workspace whose `BUILD.bazel` is one `rattle_binary` (or `rattle_library`) with `o3 = True` for `--release`.

## Limitations
- A **library** crate can be checked unproved (`rattle mir`) but not built into anything; proving it works with `--proved`.
- The unproved check does not type-check what only proofs cover (contracts are not evaluated).
- `rattle interface`, the other cheap step, checks declarations only and was deliberately not used for `rattle-check` (it accepts a body type error).
- Proved mode needs memory: a cold proof of the standard library took about 17 GB of RAM. The full image bakes those results into a cache, so a
  typical build is fast and light, but changes that need new proofs of large crates can still need several GB.
- Linux x86-64 with AVX2 only (upstream's limit).
