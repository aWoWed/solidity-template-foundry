# solidity-template-foundry

A Foundry starter for contracts that hold value. It ships a sample ETH vault, `src/SampleVault.sol`, and the tools that check it. You delete the vault once your own contracts land.

Foundry, Echidna and Medusa all run the same Chimera properties. On top of the unit and fuzz tests there are symbolic proofs in Echidna, differential fuzzing against a Python model, mutation testing and a Certora starter spec. The deploy script never touches a private key and makes a Safe the vault's pending owner. `package.json` holds scripts only, with no npm dependencies.

## Quick start

You need Git, Docker, Node and Foundry.

```sh
git clone --recurse-submodules <url>
npm install
npm run check
```

`npm run check` checks format and lint, builds the contracts, runs the tests and compares the gas numbers with `snapshots/`. If it passes, your setup works.

With only Git and Docker, run `docker compose run --rm check` after the clone. [CONTRIBUTING.md](CONTRIBUTING.md) has the full setup.

## Layout

| Folder | What it holds |
|---|---|
| `src/` | the contracts and their interfaces |
| `test/` | all tests. `test/recon/` holds what Foundry, Echidna and Medusa share |
| `script/` | the deploy script and its config for each chain |
| `reference-model/` | a Python version of the vault that the differential test compares with |
| `certora/` | the Certora spec and its config |
| `docker/` | the Docker image with Slither, Echidna, Medusa and Certora |
| `snapshots/` | the gas numbers that `npm run check` compares with |

## Docs

- [CONTRIBUTING.md](CONTRIBUTING.md): setup, commands and pull requests
- [documentation/conventions.md](documentation/conventions.md): rules for code, names, tests and rounding
- [documentation/testing.md](documentation/testing.md): how to test a change and replay a failure
- [documentation/fuzz-and-prove.md](documentation/fuzz-and-prove.md): Echidna, Medusa, proofs and Certora
- [documentation/static-analysis.md](documentation/static-analysis.md): forge lint, Slither, zizmor and shellcheck
- [documentation/mutation.md](documentation/mutation.md): how to check that the tests catch mistakes
- [documentation/ci.md](documentation/ci.md): what runs on each pull request and every Monday
- [documentation/deploy.md](documentation/deploy.md): how to deploy, step by step
- [documentation/pins.md](documentation/pins.md): tool versions and how to update them
- [SECURITY.md](SECURITY.md): how to report a vulnerability and the checklist before a deploy

## After creating a repo from this template

GitHub copies the files but not the settings or secrets. Do this once, right after you create the repo:

1. Set `name`, `description`, `author` and `keywords` in `package.json` and the copyright holder in `LICENSE`.
2. In a public repo, turn on private vulnerability reporting: `gh api -X PUT repos/<owner>/<repo>/private-vulnerability-reporting`. Private repos can't use it, so put a security email in `SECURITY.md` instead. Either way, set the acknowledgement time in `SECURITY.md`.
3. Protect `main` with a ruleset: require the pull request checks (`check`, `deep`, `slither`, `upload-sarif`, `zizmor`, `certora`), require branches to be up to date before merging, block force pushes and block deletion.
4. In the Actions settings, require actions pinned to a full commit SHA, allow only the actions the workflows use, and require approval for workflows from fork pull requests.
5. Add the secrets that the `fork`, `certora` and `certora-nightly` jobs need: `gh secret set MAINNET_RPC_URL` (an archive node) and `gh secret set CERTORAKEY`. Until `CERTORAKEY` is set, the `certora` job fails. A pull request from a branch of the repo runs that job with the key before anyone has reviewed it. Fork pull requests never get the key, so `certora` always fails on them. For local Certora runs, put `CERTORAKEY` in `.env`.
6. Put your Safe into `safe` in `script/config/1.toml` and set `placeholder = false`. Then replace `test_loadConfig_revertsWith_SafeNotSet_onMainnet` in `test/script/DeployVault.t.sol`: it checks that the shipped `1.toml` has no Safe, so it fails once yours is in. Sepolia ships with `owner = "deployer"` and no Safe. To use Safe mode there, set `owner = "safe"` and `safe`.
7. In a private repo, the `upload-sarif` job needs GitHub Code Security. Without it, remove that job, keep the SARIF artifact and take `upload-sarif` out of the ruleset from step 3.
8. Without a Certora key, delete `.github/workflows/certora.yml` and take `certora` out of the ruleset from step 3. Then delete `&& github.base_ref != 'main'` from the `certora-compile` job in `ci.yml`, so that pull requests into `main` still compile the spec.

Then, from time to time:

- In a public repo, GitHub turns off scheduled workflows after 60 days without activity in the repo. `gh workflow list --all` shows the ones that are off, and `gh workflow enable nightly.yml` turns the Monday run back on.
- Once a quarter, compare the tooling with the template and port what changed:
  ```sh
  git remote add template <template-url>   # first time only
  git fetch template
  git diff HEAD template/main -- docker .devcontainer compose.yaml package.json .github foundry.toml echidna.yaml medusa.json slither.config.json
  ```

When your own contracts land, delete `src/SampleVault.sol`, its interface `src/interfaces/ISampleVault.sol`, its unit tests, the vault mocks (keep `test/mocks/MockSafe.sol` and `test/mocks/RoundingExample.sol`), `test/diff/SampleVaultDiff.t.sol`, `test/gas/SampleVault.gas.t.sol` and `snapshots/SampleVault.json`. Write gas tests for your contracts in `test/gas/` and regenerate `snapshots/` with `npm run gas:snapshot`.

Rewrite `test/setup/VaultFixture.sol` for your contracts, but keep `test/setup/BaseTest.sol` and `test/helpers/`. Delete the rounding example (`test/mocks/RoundingExample.sol` and `test/unit/RoundingExample.t.sol`) once your own math has tests like it. Rewrite the Chimera harness too, but keep its four entry points: `CryticTester`, `CryticToFoundry`, `CryticProofs` and `ProofsToFoundry`. Rewrite the Python model as well and empty the table of [known equivalent mutants](documentation/mutation.md#known-equivalent-mutants). Give each core contract its own Certora conf and spec, each with its own `certora:<name>` script and [its own calls in CI](documentation/fuzz-and-prove.md#certora). In `script/DeployVault.s.sol`, keep `loadConfig()`, `parseConfig()` and every check that runs before the deploy, then rewrite the rest for your contracts.
