#!/usr/bin/env bash
# Runs inside the clean-room container. Installs the toolchain archive the way a user would,
# then runs a command inside a copy of an example. Arguments: <archive> <example-dir> <command...>
set -euo pipefail
archive=$1 example=$2; shift 2
mkdir -p "$HOME/tc" && tar -xzf "$archive" -C "$HOME/tc"
RATTLE_HOME=$(echo "$HOME"/tc/rattle-*-linux-x86_64)
export RATTLE_HOME
(cd "$RATTLE_HOME" && sha256sum --quiet -c SHA256SUMS)
export PATH=$RATTLE_HOME/bin:$PATH
sed "s|@RATTLE_HOME@|$RATTLE_HOME|" "$RATTLE_HOME/share/rattle.bazelrc.template" >> "$HOME/.bazelrc"
cp -R "$example" "$HOME/project"
export PROJECT=$HOME/project
cd "$HOME/project"
"$@"
