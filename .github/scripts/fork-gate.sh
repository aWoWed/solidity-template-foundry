#!/bin/sh
# Tells the fork job whether MAINNET_RPC_URL is set.
set -eu
if [ -n "$MAINNET_RPC_URL" ]; then
  echo "has_rpc=true" >> "$GITHUB_OUTPUT"
else
  echo "has_rpc=false" >> "$GITHUB_OUTPUT"
  echo "::notice::MAINNET_RPC_URL not set; fork skipped"
fi
