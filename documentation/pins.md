# Pins and dependencies

Every tool except [shellcheck](static-analysis.md#shellcheck) has a fixed version, its pin, so that everyone and CI run the same one. Nothing bumps a pin for you. Most pins are in `docker/Dockerfile`, together with the hash that each download has to match. The Python tools install from lock files with hashes. The base image is pinned by digest.

Three downloads aren't checked against a pinned hash:

- The solc that forge fetches, on your machine and in the CI jobs that run forge.
- Foundry in those CI jobs.
- The apt packages of the image build: `unzip`, `git`, `ca-certificates`, `sudo`, `openssh-client` and `gnupg`. Ubuntu's archive drops old package versions, so a pinned one would break the build.

## Bumping a pin

1. Take the newest release that is at least 7 days old.
2. Get the new value with the command in the table, then change every place the table names.
3. If the project publishes attestations, check the file you downloaded: `gh attestation verify <file> --repo <owner>/<repo>`.
4. Run the tool again and look at anything new it reports. After a Foundry bump, also run `npm run gas:snapshot` and review the JSON diff.

| Pin | Where it is | How to get the new value |
|---|---|---|
| [Foundry](static-analysis.md#forge-lint) | Its `ADD` line in the Dockerfile (URL and hash), `FOUNDRY_VERSION` in `ci.yml` and `nightly.yml`, the `foundryup --install` line in `CONTRIBUTING.md` | `gh api repos/foundry-rs/foundry/releases/tags/<tag> --jq '.assets[]\|.name+" "+.digest'` |
| [uv](testing.md#differential-fuzzing), [Echidna](fuzz-and-prove.md#echidna-fuzzing), [Bitwuzla](fuzz-and-prove.md#proofs), [Medusa](fuzz-and-prove.md#medusa), Java | One `ADD` line each in the Dockerfile | The same command for `astral-sh/uv`, `crytic/echidna`, `bitwuzla/bitwuzla`, `crytic/medusa` or `adoptium/temurin21-binaries` |
| solc | `solc` in `foundry.toml`, the pragma of every Solidity file (`git grep -l "pragma solidity 0.8.39" -- "*.sol"`), the solc `ADD` and `RUN` lines in the Dockerfile, `"solc"` in `certora/confs/*.conf` | `curl -fsSL https://binaries.soliditylang.org/linux-amd64/list.json` |
| EVM version | `evm_version` in `foundry.toml`, `"solc_evm_version"` in `certora/confs/*.conf` | See [EVM version](#evm-version) |
| [Python](testing.md#differential-fuzzing) | `uv python install 3.13` and both `uv venv --python 3.13` lines in the Dockerfile, the compile command in both `.in` files and under [Python tools](#python-tools), the header of both lock files | `docker compose run --rm tools uv python list 3.13`. Move to a newer version before 3.13 reaches its end of life. Run `npm run test:diff` after the bump |
| [Python tools](static-analysis.md#slither) | `docker/requirements/tools.in`, `docker/requirements/certora.in` and their lock files | See [Python tools](#python-tools) |
| Base image | Both `FROM ubuntu:24.04@sha256:` lines in the Dockerfile, which carry the same digest | `docker buildx imagetools inspect ubuntu:24.04` |
| GitHub Actions | Every `uses: <action>@<sha> # <tag>` in `ci.yml`, `nightly.yml` and `certora.yml`. Each action is written out once per file and reused as `*name` | `gh api repos/<owner>/<repo>/commits/<tag> --jq .sha` |
| forge-std, Chimera | `lib/<dep>` and `foundry.lock` | See [Submodules and foundry.lock](#submodules-and-foundrylock) |

A different solc fails the build at once, because every pragma is exact.

### Python tools

Change the version in the `.in` file, then write the lock file again:

```sh
docker compose run --rm tools sh -c 'cd docker/requirements && uv pip compile --universal --generate-hashes --python-version 3.13 --output-file tools.txt tools.in'
```

For certora-cli, end the command with `certora.txt certora.in`. Test that bump with `npm run certora` before you merge.

Slither, Echidna and Medusa all compile through `crytic-compile`. After you bump it, run `npm run slither`, `npm run echidna:verify` and `npm run medusa -- --timeout 120`, one after the other.

### Echidna

Bump Bitwuzla, the solver that Echidna uses, together with Echidna. Take the version that Echidna's own Dockerfile installs.

Then check that `npm run echidna:verify` still notices a bad proof. Try each of these on its own and undo it afterwards. Each time the command should exit 1:

- A proof and its canary ([what that is](fuzz-and-prove.md#proofs)) share one function, such as `_accounting` in `test/recon/Proofs.sol`. Put `precondition(false)` at the start of that function. The canary should then read `verified`.
- Make `withdraw` in `src/SampleVault.sol` revert while deposits are paused. `prove_withdrawAlwaysPossible` should then fail.
- Run `PROOF_SECONDS=1 npm run echidna:verify`. At least one proof should then not read `verified`. Editing `symExecTimeout` in `echidna.yaml` doesn't do this, because the runner sets its own time limit.

## EVM version

The repo uses `prague`, the newest version that Slither, Echidna, Medusa and Certora all handle (checked on 2026-12-09). Don't raise it just because forge supports a newer one. Medusa v1.5.1 fails on Osaka and can still report a test as passed.

To change it, try the new name with `forge build --evm-version <name>`. Then change `foundry.toml` and the Certora conf in one commit, because nothing warns you when they differ. Run `npm run check`, `npm run certora -- --compilation_steps_only` and every other tool.

To check that a newer version works in every tool, write one throwaway contract that uses an opcode of that version, with a handler that asserts on it. Run Slither, both Echidna modes, Medusa and `npm run certora -- --compilation_steps_only` on it. The handler has to pass everywhere. Don't commit the contract.

An L2 is often behind mainnet. For an L2, use the newest version that the chain supports and run every tool again.

## Submodules and foundry.lock

forge-std and Chimera are git submodules in `lib/`. Change them only from Linux, WSL or the Dev Container. To move one to a release tag:

```sh
git -C lib/<dep> fetch --tags origin
forge install <dep>@<tag>
```

Commit `lib/<dep>` and `foundry.lock` together. Otherwise `forge build --locked` fails.

## If something goes wrong

- **`forge build --locked` fails in CI after a `forge install` on Windows.** forge on Windows writes the path into `foundry.lock` with a backslash, `"lib\\<dep>"`, which Linux doesn't recognise. Run the install again from Linux, WSL or the Dev Container and look for a backslash in the `foundry.lock` diff before you commit.
- **`Tag ... not found` from `forge install`.** Your clone doesn't have the tag yet. The failed install also removed `lib/<dep>`. Run `git submodule update --init lib/<dep>` and `git -C lib/<dep> fetch --tags origin`, then install again.
- **`target or .gitmodules has existing changes` from `forge install`.** An old entry is left in `.git/config`. Remove it with `git config --remove-section submodule.lib/<dep>`.
