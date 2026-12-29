#!/bin/sh
# Without CERTORAKEY `npm run certora` only compiles and passes, so this script fails first.
set -eu
if [ -z "$CERTORAKEY" ]; then
  echo "::error::CERTORAKEY is not set"
  exit 1
fi
CONTAINER_USER="$(id -u):$(id -g)" npm run certora
