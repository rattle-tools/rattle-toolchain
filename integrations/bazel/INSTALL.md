# Installing this toolchain archive

Unofficial community build of Rattle (https://github.com/anthropics/rattle).
Linux x86-64 only. Requires AVX2, gcc, Bazel (or Bazelisk) 9.3.1 and network
access for Bazel module downloads.

    tar -xzf rattle-<version>-linux-x86_64.tar.gz
    export RATTLE_HOME=$PWD/rattle-<version>-linux-x86_64
    export PATH=$RATTLE_HOME/bin:$PATH
    sed "s|@RATTLE_HOME@|$RATTLE_HOME|" $RATTLE_HOME/share/rattle.bazelrc.template >> ~/.bazelrc

In your project's MODULE.bazel:

    bazel_dep(name = "rattle")

and in BUILD.bazel use `rattle_binary` / `rattle_library` from
`@rattle//bazel:rules.bzl`. See https://github.com/rattle-tools/rattle-toolchain.
