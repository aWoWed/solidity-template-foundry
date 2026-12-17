# Deploy

`script/DeployVault.s.sol` deploys the vault. You choose who signs on the command line. The `owner` key in `script/config/<chainId>.toml` decides who owns the vault:

| `owner` | Who owns the vault | Use it for |
|---|---|---|
| `"safe"`, also when the key is missing | A Safe, once it has accepted ownership in a transaction of its own | Production. The mainnet config has it |
| `"deployer"` | The account that deploys, as soon as the script finishes. No Safe check runs | Testnets and local runs only. The Sepolia and local configs have it |

On mainnet `"deployer"` reverts with `DeployerModeOnMainnet`. Any other value reverts with `UnknownOwnerMode`.

The script checks the config before it broadcasts and the vault after it deploys. If a check fails, the script reverts with an error from `script/DeployVault.s.sol` that names the problem. [Deploy-script checks](#deploy-script-checks) lists what it can't catch.

## Safe mode

1. In `script/config/<chainId>.toml` set `safe` to your Safe, `owner = "safe"` and `placeholder = false`.
   - The configs in the repo leave `safe` empty, which reverts with `SafeNotSet` in Safe mode.
   - `1.toml` also has `placeholder = true`. If you fill in the Safe but leave that, a broadcast reverts with `PlaceholderSafe`.
   - Keep `require_safe_code = true`. The script then reverts with `SafeHasNoCode` if there is no contract at the `safe` address.
2. Import the deployer key once into an encrypted keystore: `cast wallet import deployer --interactive`. Don't put the key in `.env`.
3. Set `SEPOLIA_RPC_URL` and `ETHERSCAN_API_KEY` in `.env`. Do a dry run first by leaving out `--broadcast`, then run:
   ```sh
   forge script script/DeployVault.s.sol --rpc-url sepolia --account deployer --broadcast --verify
   ```
   With a hardware wallet use `--ledger` instead of `--account deployer`. The commands here use Sepolia. For mainnet set `MAINNET_RPC_URL` and use `--rpc-url mainnet`.
4. Check these before the Safe signs:
   - The vault address matches the one in `broadcast/DeployVault.s.sol/<chainId>/run-latest.json`.
   - The source of the vault is verified on the explorer.
   - `pendingOwner()` returns the Safe.

   Then open Transaction Builder in the Safe UI and call `acceptOwnership()` on the vault.
5. Confirm that `cast call <vault> "owner()(address)" --rpc-url sepolia` returns the Safe.

## Deployer mode

Do only steps 2 and 3. `safe` can stay empty here, but `require_safe_code` and `placeholder` must still be in the config.

To hand the vault to a Safe later, run this from the deployer and then have the Safe call `acceptOwnership()` as in step 4:

```sh
cast send <vault> "transferOwnership(address)" <safe> --rpc-url sepolia --account deployer
```

## Local runs

Start `npm run chain`, then run `npm run deploy:local` in a second shell. The local config uses `owner = "deployer"`, so Anvil account #0 owns the vault as soon as the script finishes. To check:

```sh
cast call <vault> "owner()(address)" --rpc-url http://127.0.0.1:8545
```

To try Safe mode locally, set `owner = "safe"` and `safe = "0x70997970C51812dc3A010C7d01b50e0d17dc79C8"` in `script/config/31337.toml`. That address is Anvil account #1. Deploy again, then accept ownership from it:

```sh
cast send --unlocked --from 0x70997970C51812dc3A010C7d01b50e0d17dc79C8 <vault> "acceptOwnership()" --rpc-url http://127.0.0.1:8545
```

## Deploy-script checks

`run()` and the functions below it in `script/DeployVault.s.sol` show when each check runs. These are the limits:

- **A wrong address in `safe` can pass.** If that address has code but can't call `acceptOwnership()`, the vault stays without an owner for good.
- **The check that `safe` looks like a Safe only catches typos.** Any contract passes if its `getThreshold()` returns 1 or more and its `getOwners()` isn't empty. It runs only with `require_safe_code = true` and `placeholder = false`.
- **A dry run doesn't catch `placeholder = true`.** `PlaceholderSafe` comes only with `--broadcast` or `--resume`.
