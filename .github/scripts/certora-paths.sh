#!/bin/sh
# Skips the compile step of certora-compile when none of the paths below changed.
# HEAD is the merge commit of the pull request, HEAD^1 its base branch.
set -eu
if git diff --quiet HEAD^1 HEAD -- \
  src \
  certora \
  lib \
  foundry.toml \
  package.json \
  compose.yaml \
  docker/Dockerfile \
  docker/requirements/tools.txt \
  docker/requirements/certora.txt \
  docker/scripts/certora \
  .github/workflows/ci.yml \
  .github/scripts/certora-paths.sh
then
  echo "run=false" >> "$GITHUB_OUTPUT"
  echo "::notice::certora-compile skipped: none of its paths changed"
else
  echo "run=true" >> "$GITHUB_OUTPUT"
fi
