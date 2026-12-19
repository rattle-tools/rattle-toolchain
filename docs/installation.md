# Installation

All methods give you Rattle at upstream commit `3237c14...` with Bazel 9.3.1 on Linux x86-64 (AVX2).

## Docker

```sh
docker pull ghcr.io/rattle-tools/rattle:0.1.0     # or istra23/rattle:0.1.0
docker run --rm -it -v "$PWD":/workspace ghcr.io/rattle-tools/rattle:0.1.0
```

0.1.0 is a full-source image (~2 GB) with the toolchain in `/opt/rattle/rattle` and the compiler at
`/usr/local/bin/rattle`. Images built from the archive (later versions, see `Dockerfile`) install to
`/opt/rattle` and set `/etc/bazel.bazelrc`.

## Toolchain archive

```sh
curl -fLO https://github.com/rattle-tools/rattle-toolchain/releases/download/v0.1.0/rattle-0.1.0-linux-x86_64.tar.gz
curl -fLO https://github.com/rattle-tools/rattle-toolchain/releases/download/v0.1.0/rattle-0.1.0-linux-x86_64.tar.gz.sha256
sha256sum -c rattle-0.1.0-linux-x86_64.tar.gz.sha256
tar -xzf rattle-0.1.0-linux-x86_64.tar.gz
export RATTLE_HOME=$PWD/rattle-0.1.0-linux-x86_64
export PATH=$RATTLE_HOME/bin:$PATH
sed "s|@RATTLE_HOME@|$RATTLE_HOME|" $RATTLE_HOME/share/rattle.bazelrc.template >> ~/.bazelrc
```

Prerequisites: gcc, Bazel/Bazelisk 9.3.1, python3, unzip, git, network for Bazel modules.
Verify the unpacked tree with `cd $RATTLE_HOME && sha256sum -c SHA256SUMS`.

## Using it from a project

`MODULE.bazel`: `bazel_dep(name = "rattle")`. The `--override_module` line written above resolves it.
Alternatively use `local_path_override(module_name = "rattle", path = "<RATTLE_HOME>/rattle")`.
The archive does not include upstream tests or examples.

## CPU requirements

x86-64 only, AVX2 required (upstream). Check: `grep -qw avx2 /proc/cpuinfo`. Not supported:
ARM (including Apple Silicon without emulation), macOS and Windows natively.
