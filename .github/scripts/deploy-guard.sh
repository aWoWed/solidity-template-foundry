#!/bin/sh
# Passes only if the broadcast fails with PlaceholderSafe and leaves no broadcast/ record.
# Meant for a fresh CI checkout. A local run leaves script/config/4242.toml, anvil.log and deploy.log behind.
# On the host, anvil also keeps running on 8545.
set -eu
cat > script/config/4242.toml <<'EOF'
chain_id = 4242
safe = "0x41675C099F32341bf84BFc5382aF534df5C7461a"
require_safe_code = true
placeholder = true
EOF
anvil --chain-id 4242 --port 8545 > anvil.log 2>&1 &
for _ in $(seq 50); do cast chain-id --rpc-url http://127.0.0.1:8545 > /dev/null 2>&1 && break; sleep 0.2; done
forge script script/DeployVault.s.sol --rpc-url http://127.0.0.1:8545 --broadcast --unlocked \
  --sender 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266 > deploy.log 2>&1 && rc=0 || rc=$?
cat deploy.log
test "$rc" -ne 0
grep -q "PlaceholderSafe" deploy.log
test ! -e broadcast/DeployVault.s.sol/4242
echo "deploy guard held: exit $rc, PlaceholderSafe, no broadcast record"
