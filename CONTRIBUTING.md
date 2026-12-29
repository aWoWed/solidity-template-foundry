# Contributing

## Setup

You need Git, Docker, Node (any current version) and Foundry.

1. Clone the repo with its submodules: `git clone --recurse-submodules <url>`. In an existing clone run `git submodule update --init --recursive`.
2. Install the Foundry version that CI uses. `FOUNDRY_VERSION` in `.github/workflows/ci.yml` names it:
   ```sh
   foundryup --install v1.10.1
   ```
3. Run `npm install`. It downloads nothing and turns on a hook that checks format and lint on every commit.
4. Run `npm run check`. If it passes, your setup works.

Forge runs on your machine. Slither, zizmor, Echidna, Medusa, Certora and the comparison with the Python model run in Docker, in one image built from `docker/Dockerfile`. The first of these commands builds the image, which takes about 1.1 GB of disk. Certora adds about 0.4 GB the first time `npm run certora` runs. It needs the network on every run.

### Docker only

Without Node and Foundry, run the same things through Docker:

| Shortcut | Docker command |
|---|---|
| `npm run check` | `docker compose run --rm check` |
| `npm run build` | `docker compose run --rm tools forge build` |
| `npm test` | `docker compose run --rm tools forge test` |
| `npm run format:check` | `docker compose run --rm tools forge fmt --check` |
| `npm run lint` | `docker compose run --rm tools forge lint -D warnings` |

For any other script, copy its command from `package.json`. The one for Slither is `docker compose run --rm tools slither . --config-file slither.config.json`.

`docker/scripts/forge/check.sh` and `mutation.sh` run the same steps as `npm run check` and `npm run mutation` in `package.json`. When you change one, change the other.

An editor that supports Dev Containers can open the repo inside the image's `dev` target, which adds sudo, ssh and gpg. There is no Node in it, so type the tool commands directly, such as `slither . --config-file slither.config.json` or `forge test --profile diff`. Certora isn't in it either. Run `npm run certora` outside the container.

### Windows

The shortcuts work in PowerShell and Git Bash.

- In PowerShell, put quotes around the `--` before extra flags: `npm run medusa '--' --timeout 60`. Without them npm stops with `EUNKNOWNCONFIG`.
- If PowerShell doesn't find `forge`, add `%USERPROFILE%\.foundry\bin` to your Path.
- Git Bash turns an argument that starts with `/` into a Windows path. Put `MSYS_NO_PATHCONV=1` in front of the command to stop that.
- The forge commands stay on your machine, because the repo mounted into Docker is slower than your own disk.
- Change submodules and `foundry.lock` only from Linux, WSL or the Dev Container ([why](documentation/pins.md#if-something-goes-wrong)).

## Commands

These run on your machine:

| Command | What it does |
|---|---|
| `npm run check` | Format, lint, build, tests and gas. Run it before you push |
| `npm test` | Unit, fuzz, invariant, proof and deploy-script tests. The fork test is skipped if its RPC URL isn't set |
| `npm run test:deep` | The same tests with many more random inputs |
| `npm run test:fork` | Tests the deploy script on a copy of mainnet. Needs `MAINNET_RPC_URL` from an archive node |
| `npm run format` | Fixes the format |
| `npm run gas:snapshot` | Saves new gas numbers to `snapshots/` |
| `npm run mutation` | Checks that the tests catch small mistakes put into `src/` ([how it works](documentation/mutation.md)) |
| `npm run chain` | Starts a local Anvil node |
| `npm run deploy:local` | Deploys to that node from one of Anvil's test accounts. You don't need a key |

`build`, `clean`, `coverage`, `gas-report`, `format:check` and `lint` each run one forge command, and `package.json` shows its flags.

These run in Docker:

| Command | What it does |
|---|---|
| `npm run test:diff` | Compares the vault with its Python model ([how it works](documentation/testing.md#differential-fuzzing)) |
| `npm run mutation:docker` | The same as `npm run mutation`, in less than half the time on Windows. It keeps no results for the next run |
| `npm run slither` | Looks for known bug patterns in `src/` |
| `npm run echidna:fuzz` | Fuzzes with Echidna for 30 minutes |
| `npm run medusa` | Fuzzes with Medusa for 30 minutes |
| `npm run campaign` | Fuzzes with Foundry and Medusa and runs the mutation tests, about 45 minutes in all for the sample vault. Needs Foundry too ([how it works](documentation/fuzz-and-prove.md#the-long-run)) |
| `npm run echidna:verify` | Runs the proofs, 3 minutes at most ([how to read the result](documentation/fuzz-and-prove.md#proofs)) |
| `npm run certora` | Checks the vault with Certora. It uploads the sources, so [read this first](documentation/fuzz-and-prove.md#certora) |
| `npm run zizmor` | Looks for security problems in the GitHub workflows |
| `npm run test:verify` | Tests the script behind `echidna:verify` |

Flags for the tool itself go after `--`: `npm run medusa -- --timeout 60`.

### Gas

`test/gas/` records the gas of each vault call that changes state, in `snapshots/SampleVault.json`. `npm run check` fails when a gas number there changes, is new or is gone. If you expected that, run `npm run gas:snapshot` and commit the JSON. Each file in `snapshots/` holds the numbers of one gas test file. If you delete that test file, delete its JSON too.

## Branches and pull requests

- Open your pull request into `main`.
- Write commit subjects as `type(scope): subject`, 100 characters at most. For example: `feat(vault): add a withdrawal limit`.
- Run `npm run check` before you push. The commit hook covers only format and lint.

## If something goes wrong

- **Forge fails with `Permission denied` in Docker on Linux.** The container runs as user 1000 and your user id is a different one. Put `CONTAINER_USER=<uid>:<gid>` in `.env`, with the numbers that `id -u` and `id -g` print. For rootless Docker or Podman use `CONTAINER_USER=0:0`.
- **The Monday run has stopped.** In a public repo, GitHub turns off scheduled workflows after 60 days without activity. Turn it back on with `gh workflow enable nightly.yml`.
- **You use a Mac.** The setup isn't tested there. The image is `linux/amd64`, because Medusa has no Linux build for arm64, so on Apple Silicon it runs under emulation.
