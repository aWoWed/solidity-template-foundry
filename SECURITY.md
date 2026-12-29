# Security policy

## Reporting a vulnerability

Please report a vulnerability privately. Open the repository's **Security** tab and choose **Report a vulnerability** (GitHub private vulnerability reporting). Don't open a public issue or pull request for it.
<!-- owner-editable SLA -->
Reports are acknowledged within 72 hours.

In scope:

- the contracts in `src/`
- the deploy script and its configs in `script/`
- the CI workflows and their scripts in `.github/`
- the Docker image in `docker/`, `compose.yaml` and `.devcontainer/devcontainer.json`
- the scripts in `package.json`

`src/SampleVault.sol` is only a sample that repos made from this template delete. Report bugs in it anyway, because every new repo starts from it.

To run the tools yourself, see [testing.md](documentation/testing.md), [fuzz-and-prove.md](documentation/fuzz-and-prove.md) and [static-analysis.md](documentation/static-analysis.md).

## Pre-deploy checklist

Go through this list for every production deploy, on the exact commit you are about to deploy.

- [ ] All pull request checks are green on the release commit. A nightly run on it is green too (`gh workflow run nightly.yml --ref <tag>`). The fork test and the Certora Prover ran for real in it, not skipped or compile-only.
- [ ] `npm run campaign` has passed on the release commit.
- [ ] A dry run without `--broadcast` against the target RPC passes.
- [ ] The target chain supports the `evm_version` in `foundry.toml`.
- [ ] The signer is a keystore (`--account`) or a hardware wallet (`--ledger` or `--trezor`), never a raw private key.
- [ ] `script/config/<chainId>.toml` has `owner = "safe"` and `placeholder = false`. You checked the owners and the threshold of its `safe` on the explorer of the target chain. `owner = "deployer"` is for testnets and local runs only.
- [ ] The Safe signers are ready to sign `acceptOwnership()` right after the deploy, once the checks in [step 4 of Safe mode](documentation/deploy.md#safe-mode) pass.
- [ ] Mutation survivors are reviewed and the table of [known equivalent mutants](documentation/mutation.md#known-equivalent-mutants) is up to date.
- [ ] For value-critical contracts, Certora has run on the final spec with every rule verified.
