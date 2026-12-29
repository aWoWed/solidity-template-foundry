#!/bin/sh
# Writes the score to the job summary, or the last mutant or forge error when the run did not finish.
set -eu
echo "### Mutation testing" >> "$GITHUB_STEP_SUMMARY"
grep -E 'Mutation Score:|Testing mutant:|^Error:' mutation.log | tail -n 1 >> "$GITHUB_STEP_SUMMARY"
