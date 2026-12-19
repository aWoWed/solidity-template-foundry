#!/bin/sh
# Forge copies src, script and test for every mutant, which is slow on a Windows bind mount.
# If the mutation tests start to read another file or folder, add it to the cp line.
set -e
mkdir /tmp/repo
cp -R foundry.toml lib script src test /tmp/repo
cd /tmp/repo
exec forge test --profile mutation --mutation-timeout 120 --mutate "$@"
