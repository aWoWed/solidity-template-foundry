# Security policy

## Reporting a vulnerability

Please report vulnerabilities privately. Open the repository's **Security** tab and choose **Report a vulnerability** (GitHub private vulnerability reporting). Do not open a public issue or pull request for one.
<!-- owner-editable SLA -->
Reports are acknowledged within 72 hours.

The scope covers the contracts in `src/`, the deploy script and configs in `script/`, the CI workflows in `.github/workflows/`, the tool image in `.devcontainer/`, `compose.yaml` and the scripts in `package.json`. `src/SampleVault.sol` is only an example that derived repos delete. Report bugs in it anyway, because every new repo starts from it.

How to run and triage each tool is in [SECURITY_TOOLS.md](SECURITY_TOOLS.md).

## Pre-deploy checklist

Go through this list for every production deploy, on the exact commit you are about to deploy.

- [ ] The PR tier is green on the release commit. A nightly run on that commit (`gh workflow run nightly.yml --ref <tag>`) is green, with the fork test and the Certora Prover run for real, not skipped or compile-only.
- [ ] A dry run without `--broadcast` against the target RPC passes.
- [ ] `evm_version` in `foundry.toml` is supported by the target chain.
- [ ] The signer is a keystore (`--account`) or a hardware wallet (`--ledger`/`--trezor`), never a raw private key.
- [ ] `script/config/<chainId>.toml` has `owner = "safe"`, `placeholder = false` and a `safe` whose owners and threshold you checked on the target chain's explorer. `owner = "deployer"` is for testnets and local runs only.
- [ ] The Safe signers are ready to sign `acceptOwnership()` right after the deploy, once the checks in [README Deploy step 4](README.md#deploy) pass.
- [ ] Mutation survivors are reviewed and `## Known equivalent mutants` in SECURITY_TOOLS.md is current.
- [ ] For value-critical contracts, Certora has run at spec freeze with every rule verified.
