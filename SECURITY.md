# Security policy

## Reporting

Report vulnerabilities in this repository's scripts, workflows, images or archives privately via
GitHub's "Report a vulnerability" (Security tab). Please do not open public issues for them.
Issues in Rattle itself belong to the upstream project, which states that it is not maintained.

## What this project does and does not claim

- This is an unofficial community distribution. It is not affiliated with Anthropic.
- Upstream states Rattle "is not security audited" and must not be used for deployment or for
  verification of untrusted or malicious code. The same applies here. Do not feed untrusted source,
  build files or caches to these images or archives.
- Upstream: "A check does not defend against hostile build files or forged caches. Do not share
  AnTT's or Bazel's cache with people or jobs that you do not trust." CI here therefore uses no
  shared proof caches on pull requests.
- The distributed `rattle` executable statically links AnTT and musl and is built without checking
  its own proofs; theorems about the compiler do not strictly carry over to it. It is not formally
  verified. Proofs end at an unproved model of x86 and Linux.
- Not production ready. Linux x86-64 with AVX2 only.

## Supply chain

- Upstream source is pinned by commit in `upstream.lock`.
- Toolchain archives are reproducible from the pinned inputs by `scripts/package-toolchain.sh`
  (byte-identical across runs) and each carries `SHA256SUMS`; release checksums are recorded in
  `RELEASES.sha256` and verified by CI, the Dockerfile and `setup-rattle`.
- Bazel is downloaded with a pinned SHA-256.
- Images: OCI labels; releases built by CI carry an SBOM and max-mode provenance attestation.
  The legacy 0.1.0 image was built locally and has none.
- Publishing credentials live only in the protected `release` environment; PRs cannot read them.
