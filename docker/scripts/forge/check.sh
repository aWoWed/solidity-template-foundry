#!/bin/sh
set -e
forge fmt --check
forge lint -D warnings
forge build --locked --sizes
forge test
rm -rf cache/gas-check
forge test --profile gas-check
# plain diff: git diff would flag mode 777 on every file from a Windows host
diff -r snapshots cache/gas-check
