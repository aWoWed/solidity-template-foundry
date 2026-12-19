#!/bin/sh
# Fork pull requests get no CERTORAKEY. Without it only the compile step runs,
# which still checks solc, the conf and the spec.
set -eu
if [ -z "${CERTORAKEY:-}" ]; then
  echo "::notice::CERTORAKEY is not available to this run: certora runs compile-only"
  case " $* " in
    *" --compilation_steps_only "*) ;;
    *) set -- "$@" --compilation_steps_only ;;
  esac
fi
exec certoraRun "$@"
