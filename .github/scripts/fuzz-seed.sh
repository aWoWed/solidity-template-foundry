#!/bin/sh
# Picks a random fuzz seed for the next step and writes the replay command to the job summary.
set -eu
seed="0x$(od -An -N8 -tx1 /dev/urandom | tr -d ' \n')"
[ "${#seed}" -eq 18 ] || { echo "::error::no seed read from /dev/urandom"; exit 1; }
echo "seed=$seed" >> "$GITHUB_OUTPUT"
# shellcheck disable=SC2016 # the backticks are Markdown
{
  printf '### %s\n\n' "$SUMMARY_TITLE"
  printf 'Commit: `%s`\n' "$GITHUB_SHA"
  if [ -n "${PR_HEAD:-}" ]; then
    printf "\nPR head: \`%s\` (the commit above is GitHub's temporary merge commit)\n" "$PR_HEAD"
  fi
  printf '\nReplay: `%s --fuzz-seed %s`\n' "$REPLAY" "$seed"
} >> "$GITHUB_STEP_SUMMARY"
echo "::notice::$GITHUB_JOB seed $seed"
