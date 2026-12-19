# Benchmarks

Measured on 2026-12-19 with `bench/run.sh`; nothing here is estimated. Machine: AMD Ryzen 7 9800X3D (16 threads), 23 GB RAM given to WSL2, Docker Desktop 28.3.2 with the containerd image store,
Ubuntu 24.04 on WSL2. One run per cell unless the method says otherwise, so treat differences of a few percent as noise. Other applications were running on the machine.

Workload: the same `hello.rs` (a `println!`) in every image. Images: the 0.2.0 images built locally from this repository's Dockerfile (the published digests will differ), the published 0.1.0
image, and `ghcr.io/nwnuyhs/rattle:slim` (the independent reference implementation, tag `slim` as pulled on the same day; used for measurement only, nothing in this project depends on it).

## Results
| image | compressed | uncompressed | container start | unproved cold | unproved warm | peak RSS (unproved) | proved cold | proved warm | proved peak memory |
|---|---|---|---|---|---|---|---|---|---|
| 0.1.0 (single image) | 403 MB | 1503 MB | 573 ms | n/a ms | n/a ms | n/a MB | 159 s | 1 s | 13.7 GiB |
| 0.2.0 slim | 68 MB | 197 MB | 540 ms | 618 ms | 18 ms | 28 MB | n/a (no proofs) | n/a | n/a |
| 0.2.0 full | 2369 MB | 9147 MB | 583 ms | 576 ms | 16 ms | 29 MB | 90 s | 5 s | 11.2 GiB |
| 0.2.0 dev | 411 MB | 1555 MB | 558 ms | 590 ms | 32 ms | 29 MB | not measured (cold cache: same workload as 0.1.0) | - | - |
| reference slim (nwnuyhs) | 84 MB | 237 MB | 531 ms | 562 ms | 18 ms | 29 MB | n/a (no proofs) | n/a | n/a |

## Method (as implemented in `bench/run.sh`)
- **compressed**: bytes of `docker save` (the containerd store keeps layers compressed, so this approximates the pull size). The published manifests' layer sizes, read after publishing, agree: slim 68.3 MiB, dev 411.3 MiB, full 2368.9 MiB. **uncompressed**: `du -xsm /` inside the image.
- **container start**: `docker run --rm IMAGE true`, median of 7, from the host.
- **unproved cold**: a fresh container per run, `rattle-run -q --unproved hello.rs` (reference: its own `rattle-run`), median of 5, including container start. **warm**: mean of 20 consecutive compiles in one container.
- **peak RSS**: maximum resident set size of one unproved compile (`time -v`).
- **proved cold**: first proved build of `hello.rs` in a fresh container. **warm**: the second one in the same container. **peak memory**: the container's cgroup `memory.peak` after the cold run; it includes page cache, so it is an upper bound.
  The 0.1.0 proved build is `bazel build` of a one-target project, with a cold cache, the only way it had.

## What the numbers say
- **slim** is 68 MB compressed, under the 100 MB target, and 16 MB smaller than the reference slim image (84 MB). Unproved compile of the example is about 0.02 s warm; a fresh container is dominated by Docker's own start (about 0.55 s).
  Peak memory for a compile is about 29 MB. All slim images are the same speed within noise, which is expected: they run the same compiler on the same standard library.
- **full** is large (2.4 GB compressed, 9.1 GB unpacked) because it carries the standard library's proof results (about 7 GB uncompressed) and Bazel. In return, the first proved build took 90 s instead of 159 s,
  and a second one 5 s. The first run still takes a minute and a half because Bazel must load and check against the cache, and about 11 GiB of memory (upper bound) were used. That is less than the 17 GB of a cold proof, not small.
  The reference project's full image is about 4 GB (its own documentation); it was not pulled for this run, so no measured figure is given here.
- **dev** is about the size of the 0.1.0 image (411 MB against 403 MB). Its proofs start from a cold cache and cost the same as in 0.1.0, so the proved column was not re-measured.
- 0.1.0 had no unproved path in its image; the column is `n/a`, not zero.
- Offline proving was tested functionally (`tests/integration`, `--network none`) rather than timed.

## Reproduce
```sh
scripts/build-image.sh slim rattle:0.2.0-slim-local   # likewise full and dev
bench/run.sh "0.1.0=ghcr.io/rattle-tools/rattle:0.1.0:legacy" "0.2.0 slim=rattle:0.2.0-slim-local:cli" \
  "0.2.0 full=rattle:0.2.0-full-local:cli" "0.2.0 dev=rattle:0.2.0-dev-local:clinp" "reference slim=ghcr.io/nwnuyhs/rattle:slim:ref"
```
Needs about 25 GB of free memory-plus-swap for the full image's proved runs and 30 GB of disk.
