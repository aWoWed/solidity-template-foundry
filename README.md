# solidity-template-foundry

A Foundry starter for contracts that hold value, with a delete-me ETH vault (`src/SampleVault.sol`) and the tooling that checks it. Foundry, Echidna and Medusa all run the same Chimera properties. On top of the unit and fuzz tests there are symbolic proofs in Echidna, differential fuzzing against a Python model, mutation testing and a Certora starter spec.

The deploy script never touches a private key and makes a Safe the vault's pending owner. There are no npm dependencies either: `package.json` holds scripts only.

Every tool, library, GitHub Action and base image is pinned. [SECURITY_TOOLS.md](SECURITY_TOOLS.md) says where each pin lives and has a section for each tool. The disclosure policy and the pre-deploy checklist are in [SECURITY.md](SECURITY.md).

## Setup

Git and Docker are the only hard requirements. Forge runs on your machine. Slither, zizmor, Echidna, Medusa, Certora and the differential test run in one container built from `.devcontainer/Dockerfile`. `compose.yaml` mounts the repo into it at `/work`.

1. Clone with submodules: `git clone --recurse-submodules <url>`. In an existing clone run `git submodule update --init --recursive`.
2. For the `npm run` shortcuts, install Node (any current version) and Foundry at the version that `FOUNDRY_VERSION` names in `.github/workflows/ci.yml`:
   ```sh
   foundryup --install v1.10.1
   ```
3. Run `npm install`. It downloads nothing and points `core.hooksPath` at `.githooks`, where the `pre-commit` hook checks format and lint.
4. Run `npm run check`.

The first tool command, for example `npm run slither`, builds the image. It takes about 1.9 GB of disk. The Certora target adds about 0.4 GB the first time `npm run certora` runs. A cold build takes about a minute once the two base images are pulled. Every later run prints the cached build log before the tool starts. Each run is a fresh container that downloads solc again (about 3 s), so the tools need the network.

Without Node and Foundry, run the same things through Docker:

| Shortcut | Docker-only command |
|---|---|
| `npm run build` | `docker compose run --rm tools forge build` |
| `npm test` | `docker compose run --rm tools forge test` |
| `npm run format:check` | `docker compose run --rm tools forge fmt --check` |
| `npm run lint` | `docker compose run --rm tools forge lint -D warnings` |
| `npm run check` | `docker compose run --rm check` |
| a tool script | the command after its name in `package.json`, for example `docker compose run --rm tools slither . --config-file slither.config.json` |

In VS Code, "Reopen in Container" builds the same Dockerfile as a Dev Container. There is no Node inside, so type the tool commands directly, for example `slither . --config-file slither.config.json` or `forge test --profile diff`. Certora is not in the Dev Container. Run it from the host with `npm run certora`.

On Linux the container runs as uid 1000. If your uid is another one, forge fails with `Permission denied`, so put `CONTAINER_USER=<uid>:<gid>` in `.env` (`id -u` and `id -g` print them). With rootless Docker or Podman use `CONTAINER_USER=0:0`.

On Windows the shortcuts work in PowerShell and Git Bash.

- In PowerShell, extra flags go after a quoted `'--'`: `npm run medusa '--' --timeout 60`. A plain `--` is swallowed by PowerShell, so npm stops with `EUNKNOWNCONFIG`.
- `foundryup` installs into `%USERPROFILE%\.foundry\bin`. Add that folder to your user Path so PowerShell finds `forge`.
- Git Bash rewrites an argument that starts with `/` into a Windows path. Prefix the command with `MSYS_NO_PATHCONV=1` when a tool needs such an argument.
- The mounted repo is slower than the native disk. A cold `forge build` took 8 to 11 s in the container and 5 s natively. `forge test` took 5 s against 2.5 s. That is why the forge shortcuts stay native.
- Do not change submodules or `foundry.lock` from Windows. Use Linux, WSL or the Dev Container ([why](SECURITY_TOOLS.md#submodules-and-foundrylock)).

macOS is not tested. The image is `linux/amd64`, because Medusa has no Linux arm64 build, so Apple Silicon runs it under emulation.

## Commands

These run natively and need Foundry:

| Script | What it does |
|---|---|
| `test` | `forge test`: unit, fuzz, invariant, proof, deploy-script and helper self-test suites. The fork suite skips without an RPC URL |
| `test:deep` | Profile `ci-deep`: 10,000 fuzz runs, invariants at depth 256 for 120 s each |
| `test:fork` | The real deploy script on a mainnet fork. Needs an archive `MAINNET_RPC_URL` |
| `deploy:local` | Deploys to `chain` from unlocked Anvil account #0, with no key involved |
| `check` | The PR gate: fmt, lint, `forge build --locked --sizes`, `forge test` and the gas check |
| `gas:snapshot` | Profile `gas`: runs `test/gas/` and rewrites `snapshots/` |
| `mutation` | `forge test --mutate` with the `mutation` profile. `-- src/X.sol` scopes it to one file |

`build`, `clean`, `coverage`, `gas-report`, `format`, `format:check` and `lint` each wrap a single forge command (the flags are in `package.json`). `chain` starts `anvil`. `prepare` runs on `npm install` and sets the hooks path.

These start the container:

| Script | What it does |
|---|---|
| `test:diff` | Profile `diff`, the only one with ffi: the vault against `reference-model/vault_model.py` |
| `slither` | Slither with `slither.config.json` |
| `echidna:verify` | Symbolic proofs on `CryticProofs`. Read the verdicts, not the exit code (below) |
| `echidna:fuzz` | Echidna assertion fuzzing on `CryticTester` |
| `medusa` | Medusa fuzzing on `CryticTester` |
| `certora` | Certora Prover on `certora/confs/SampleVault.conf`. Needs `CERTORAKEY`. Without one, `npm run certora -- --compilation_steps_only` still type-checks the spec |
| `zizmor` | Audits the workflows |

Tool flags go after `--`, for example `npm run medusa -- --timeout 60`.

`npm run echidna:verify` prints one verdict line for each of the three `prove_*` proofs and the three `check_reach_*` canaries. Every `prove_*` must say `verified` and every `check_reach_*` must say `failed!`. Any other verdict or a canary that holds means the proof is not trusted. The exit code proves nothing. A good run exits 1 because the canaries fail, so npm prints its error banner after it. A run that cannot start exits 1 as well.

To check another entry point, run the script's command from `package.json` yourself with that name after `--contract`. `npm run echidna:verify -- --contract <Name>` does not work, because Echidna rejects a second `--contract` as an `Invalid option`.

`test/gas/` records the gas of each state-changing vault call in `snapshots/SampleVault.json`. `npm run check` writes fresh snapshots to `cache/gas-check` and fails on any changed, added, removed or stale entry. If the change is intended, run `npm run gas:snapshot` and commit the JSON. `gas:snapshot` does not delete a snapshot file that no test writes any longer, so delete that file by hand when the check reports it.

## CI tiers

`ci.yml` runs on every pull request and on pushes to `main`. Every job has a time cap, so no chain of dependent jobs runs past 10 minutes. `certora` is the one exception, because a prover run waits for Certora's cloud. Forge jobs install Foundry with the Foundry Action. Tool jobs build the image and call the same npm scripts as you do.

| Job | Runs | Cap |
|---|---|---|
| `check` | `npm run check` | 10 min |
| `deep` | `npm run test:deep` | 10 min |
| `slither`, then `upload-sarif` | Slither SARIF. A separate job uploads it and is the only one with `security-events: write` | 8 + 2 min |
| `zizmor` | `npm run zizmor` | 8 min |
| `certora` | Pull requests that touch `src/`, `certora/`, `foundry.toml`, `compose.yaml`, the Dockerfile or a Python lock. `npm run certora` with `CERTORAKEY`, the compile step only without it | 30 min |

`nightly.yml` runs at 03:00 UTC and on manual dispatch. A pull request also triggers it when it touches a path under `pull_request.paths` in `nightly.yml`: tooling, configs, scripts, libraries and the `test/recon`, `test/diff`, `test/fork`, `test/setup` and `test/helpers` folders. `src/` is left out on purpose, so a contract-only change reaches the nightly jobs after it merges. None of them is a required check.

| Job | Runs | Cap |
|---|---|---|
| `medusa`, `echidna-fuzz` | 1,800 s campaigns with cached corpora | 45 min each |
| `mutation` | `npm run mutation`. Report only: the log is the `mutation-log` artifact and survivors do not fail the job | 60 min |
| `fuzz` | `forge test --profile nightly -j 4` with a random `--fuzz-seed`: 100,000 fuzz runs, invariants 512 × 256 for 120 s each. The job summary has the replay command | 20 min |
| `diff` | `npm run test:diff -- -j 4` with a random `--fuzz-seed`, 256 runs. Same job summary as `fuzz` | 20 min |
| `fork` | `npm run test:fork` with `FORK_REQUIRED=true`, only when `MAINNET_RPC_URL` exists | 20 min |
| `certora` | `npm run certora`. Schedule and dispatch only. Pull requests get the `ci.yml` job | 60 min |
| `deploy-guard` | Writes a throwaway placeholder config for chain 4242 and broadcasts the deploy script to a local Anvil on that chain. Passes only on a `PlaceholderSafe` revert with no broadcast record | 5 min |
| `docker-only` | `docker compose run --rm check` on a runner without Foundry, then checks that the tree is clean | 30 min |

Without `MAINNET_RPC_URL`, `fork` is skipped with a `::notice::` line. Without `CERTORAKEY`, both `certora` jobs print a notice and run only the compile step.

Pins are bumped by hand. [SECURITY_TOOLS.md](SECURITY_TOOLS.md#bumping-a-pin) lists every pin with the command that finds its new value.

## Deploy

`script/DeployVault.s.sol` takes its signer from the command line and never reads a key. The `owner` key in `script/config/<chainId>.toml` sets who owns the vault:

- `owner = "safe"` is the default when the key is absent. The vault's first owner is a Safe, which has to accept ownership in a transaction of its own. Use it for production, as the shipped mainnet config does.
- With `owner = "deployer"` the broadcasting account owns the vault when the script finishes. No Safe check runs. It is an interim single-key owner for testnets and local runs, as in the shipped Sepolia and local configs. On chain 1 it reverts with `DeployerModeOnMainnet`.

Any other value reverts with `UnknownOwnerMode`. The steps below deploy in Safe mode.

1. Put your Safe in `script/config/<chainId>.toml`, set `owner = "safe"` and `placeholder = false`. The shipped mainnet and Sepolia configs set `placeholder = true`, so a Safe-mode broadcast with them reverts with `PlaceholderSafe`.
2. Import the deployer key once into an encrypted keystore: `cast wallet import deployer --interactive`.
3. Set `SEPOLIA_RPC_URL` and `ETHERSCAN_API_KEY` in `.env`. Do a dry run first by leaving out `--broadcast`, then run:
   ```sh
   forge script script/DeployVault.s.sol --rpc-url sepolia --account deployer --broadcast --verify
   ```
   For a hardware wallet use `--ledger` instead of `--account deployer`.
4. Before the Safe signs, check that the vault address matches `broadcast/DeployVault.s.sol/<chainId>/run-latest.json`, its source is verified on the explorer and `pendingOwner()` returns the Safe. Then open Transaction Builder in the Safe UI and call `acceptOwnership()` on the vault.
5. Confirm that `cast call <vault> "owner()(address)" --rpc-url sepolia` returns the Safe.

Deployer mode needs only steps 2 and 3. The config still needs its Safe lines, but this mode ignores them. To hand the vault to a Safe later, call `transferOwnership(<safe>)` from the deployer, then have the Safe call `acceptOwnership()` as in step 4:

```sh
cast send <vault> "transferOwnership(address)" <safe> --rpc-url sepolia --account deployer
```

The script checks the config before it broadcasts and the vault after it deploys, reverting on any failure. Each check is a custom error in `script/DeployVault.s.sol`. [SECURITY_TOOLS.md](SECURITY_TOOLS.md#deploy-script-checks) has what the code cannot tell you about them.

To try it locally, start `npm run chain` and run `npm run deploy:local` in a second shell. The local config uses `owner = "deployer"`, so Anvil account #0 owns the vault as soon as the script finishes. Check it with:

```sh
cast call <vault> "owner()(address)" --rpc-url http://127.0.0.1:8545
```

To try Safe mode locally, set `owner = "safe"` in `script/config/31337.toml`, then accept ownership with Anvil account #1, the pending owner:

```sh
cast send --unlocked --from 0x70997970C51812dc3A010C7d01b50e0d17dc79C8 <vault> "acceptOwnership()" --rpc-url http://127.0.0.1:8545
```

`npm run test:fork` replays the real script on a mainnet fork at block 26,590,000, so it needs an archive RPC.

## Conventions

- Exact pragma `0.8.39`, the same as `solc` in `foundry.toml`.
- Contracts live in `src/` and their interfaces in `src/interfaces/`. Add `src/libraries/` and `src/types/` only when a project needs them.
- NatSpec on every external and public function in `src/`, on the interface, with `@inheritdoc` in the contract. In `script/` it is optional and covers `run()` and the checks that aren't obvious.
- Private and internal names in `src/`, `script/` and the helper contracts in `test/helpers/` start with `_`.
- Test names follow `test_<fn>_<behaviour>`. A revert test is `test_<fn>_revertsWith_<Error>`, with an optional `_<condition>` suffix. `<Error>` is the custom error or the `stdError` name of a panic. Fuzz tests take the same two shapes with a `testFuzz_` prefix. The Chimera `invariant_*` and `testFuzz_prove_*` names keep their form.
- `test/setup/BaseTest.sol` holds the shared actors, their labels, the funding constant and the helpers. `test/setup/VaultFixture.sol` deploys the vault and funds the actors. Vault suites inherit the fixture, while suites that deploy their own contracts or run on a fork inherit `BaseTest`. Each helper in `test/helpers/` has a self-test in a `.t.sol` file beside it.
- Contracts are immutable by default, with no proxies or initializers. A change in behaviour ships as a new deployment.
- Custom errors instead of revert strings.
- Conventional Commits: `type(scope): subject`, 100 characters at most.
- `forge fmt --check` and `forge lint -D warnings` run in the `pre-commit` hook and in `npm run check`. A lint suppression carries its reason: `// forge-lint: disable-next-line(<id>) -- <reason>`.
- No secrets in git. `.env` is gitignored and holds RPC URLs and the Etherscan key only.

### Rounding

Every multiply-divide states its rounding direction. With OpenZeppelin that is `Math.mulDiv(x, y, d, Math.Rounding.Floor)` or `Math.mulDiv(x, y, d, Math.Rounding.Ceil)`. A bare `x * y / d` always rounds down and reverts when `x * y` overflows, even if the result would fit. OpenZeppelin is not a dependency yet.

Round in the contract's favour: what a user receives rounds down and what a user pays or gives up rounds up. Rounding then never moves value from the contract to a user.

Each project keeps a table of its rounded operations. The rows below are generic ERC-4626-style examples to replace with your own.

| Operation | Formula | Direction | Favours |
|---|---|---|---|
| `deposit`: shares minted for `assets` | `assets * totalSupply / totalAssets` | Floor | vault |
| `mint`: assets charged for `shares` | `shares * totalAssets / totalSupply` | Ceil | vault |
| `withdraw`: shares burned for `assets` | `assets * totalSupply / totalAssets` | Ceil | vault |
| `redeem`: assets paid for `shares` | `shares * totalAssets / totalSupply` | Floor | vault |

If a row has to favour the user, write down why under the table. [SECURITY_TOOLS.md](SECURITY_TOOLS.md#math-and-rounding-tests) shows how to test each row.

## After creating a repo from this template

GitHub copies the files but not the settings or secrets. Do this once, right after you create the repo:

1. Set `name`, `description`, `author` and `keywords` in `package.json` and the copyright holder in `LICENSE`.
2. In a public repo, enable private vulnerability reporting: `gh api -X PUT repos/<owner>/<repo>/private-vulnerability-reporting`. Private repos cannot use it, so put a security email in `SECURITY.md` instead. Either way, set the acknowledgement time in `SECURITY.md`.
3. Protect `main` with a ruleset: require the PR-tier checks (`check`, `deep`, `slither`, `upload-sarif`, `zizmor`, `certora`), block force pushes and block deletion.
4. In the Actions settings, require actions pinned to a full commit SHA, allow only the actions the workflows use and require approval for workflows from fork pull requests.
5. Add the secrets the `fork` and `certora` jobs need: `gh secret set MAINNET_RPC_URL` (an archive node) and `gh secret set CERTORAKEY`. A pull request from a branch of the repo runs the `certora` job with the key before anyone has reviewed it. Fork pull requests never get the key.
6. Replace the Safe in `script/config/1.toml` and `script/config/11155111.toml`, then set `placeholder = false`. Sepolia ships with `owner = "deployer"`. Switch it to `owner = "safe"` once your Safe is in place.
7. In a private repo, the `upload-sarif` job needs GitHub Code Security. Without it, remove that job, keep the SARIF artifact and take `upload-sarif` out of the ruleset from step 3.

Then, from time to time:

- In a public repo, GitHub disables scheduled workflows after 60 days without repository activity. `gh workflow list --all` shows the disabled ones and `gh workflow enable nightly.yml` turns the nightly tier back on.
- Once a quarter, compare the tooling with the template and port what changed:
  ```sh
  git remote add template <template-url>   # first time only
  git fetch template
  git diff HEAD template/main -- .devcontainer compose.yaml package.json .github foundry.toml echidna.yaml medusa.json slither.config.json
  ```

When your own contracts land, delete `src/SampleVault.sol`, its interface `src/interfaces/ISampleVault.sol`, its unit tests, the vault mocks (keep `test/mocks/MockSafe.sol`), `test/diff/SampleVaultDiff.t.sol`, `test/gas/SampleVault.gas.t.sol` and `snapshots/SampleVault.json`. Write gas tests for your contracts in `test/gas/` and regenerate `snapshots/` with `npm run gas:snapshot`.

Rewrite `test/setup/VaultFixture.sol` for your contracts but keep `test/setup/BaseTest.sol` and `test/helpers/`. The Chimera harness gets rewritten too, but its four entry points stay: `CryticTester`, `CryticToFoundry`, `CryticProofs` and `ProofsToFoundry`. Rewrite the model as well and empty the [known equivalent mutants](SECURITY_TOOLS.md#known-equivalent-mutants) table. Each core contract should get its own Certora conf and spec, each with its own `certora:<name>` script. In `script/DeployVault.s.sol`, keep `loadConfig()`, `parseConfig()` and every check that runs before the deploy, then rewrite the rest for your contracts.
