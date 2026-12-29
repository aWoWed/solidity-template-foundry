# CI

## Pull requests

`ci.yml` runs these jobs on every pull request. Each one stops after 10 minutes at most.

| Job | What it runs |
|---|---|
| `check` | `npm run check` |
| `deep` | `npm run test:deep` |
| `diff` | `npm run test:diff` with a random seed. The job summary has the [replay command](testing.md#replaying-a-failure). After a failure the saved inputs are the `diff-failures` artifact |
| `slither` | `npm run slither`. The report is the `slither-sarif` artifact |
| `upload-sarif` | Sends that report to GitHub code scanning. It runs no tool and is the only job that may write to code scanning |
| `zizmor` | `npm run zizmor` and `shellcheck .github/scripts/*.sh` |
| `certora-compile` | `npm run certora -- --compilation_steps_only`, but only when the pull request goes into a branch other than `main` and changes `src/`, `certora/`, `lib/` or one of the other files listed in `.github/scripts/certora-paths.sh` |

A push to `main` runs them again, without `certora-compile`.

Pull requests into `main` also get the `certora` job of `certora.yml`. It runs `npm run certora` on the last commit of the pull request, whatever the pull request changes. It stops after 30 minutes at most and fails if the `CERTORAKEY` secret is missing. A pull request from a fork never gets the secret. Editing the title or the text starts the job again.

## Nightly

`nightly.yml` runs on every push to a pull request into `main` and on `main` every Monday at 03:00 UTC. Nightly is only the name now. To start it yourself, run `gh workflow run nightly.yml --ref <branch>`. None of these jobs blocks a merge.

| Job | What it runs |
|---|---|
| `medusa`, `echidna-fuzz` | 30 minutes of fuzzing each. The coverage reports are the artifacts `medusa-coverage` and `echidna-coverage` |
| `fuzz` | The Foundry tests with 100,000 runs per fuzz test and a random seed. The job summary has the [replay command](testing.md#replaying-a-failure). After a failure the saved inputs are the `fuzz-failures` artifact |
| `diff` | `npm run test:diff` with a random seed. Its summary has the replay command too, and its saved inputs are the `diff-failures` artifact. Pull requests use the `diff` job of `ci.yml` instead |
| `mutation` | `npm run mutation`, two hours at most, but not in the Monday run. Red when it doesn't finish. The log is the `mutation-log` artifact |
| `fork` | `npm run test:fork`. Skipped if the `MAINNET_RPC_URL` secret is missing |
| `certora-nightly` | `npm run certora`. Pull requests use `certora` or `certora-compile` instead |
| `deploy-guard` | Checks that the deploy script refuses to broadcast while the config still says `placeholder = true` |
| `docker-only` | `docker compose run --rm check` on a machine without Foundry, then checks that it left no changed files |

Without the `CERTORAKEY` secret, `certora-nightly` only checks that the contract and the spec compile.
