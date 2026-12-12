# Security tools

## Pins

`.devcontainer/Dockerfile` is the only file that downloads the tools in the image. Every release file comes in through `ADD --checksum=sha256:<hash>`, so the build checks it against its pinned SHA-256 before anything unpacks it. Both base images are pinned by digest. The Python tools install with `--require-hashes` from the hash-locked `.devcontainer/requirements.txt` and `requirements-certora.txt`. Python is pinned to 3.13 only. uv picks the patch release and checks it against the checksums built into the pinned uv. Move to a newer minor version before 3.13 reaches end of life.

Two downloads sit outside those pins. Each fresh container lets forge download solc. The forge jobs in CI install Foundry through the SHA-pinned Foundry Action. It runs foundryup, which is not pinned, so nothing there checks the result against the hash in the Dockerfile. The `fetch` stage also installs `unzip` with apt, which verifies Ubuntu's signature but pins no version. `unzip` only unpacks Bitwuzla and does not reach the final image.

The template goes beyond the usual Foundry setup in three places:

- Echidna and Medusa run nightly in CI, so a campaign runs even when nobody starts one.
- Certora runs on pull requests that touch the contracts or the specs, so a broken rule shows up in review.
- Tool downloads are pinned and checked against a SHA-256, with the exceptions above, so a replaced release file fails the build.

## Bumping a pin

Pins are bumped by hand. The steps are the same for every pin:

1. Respect a 7-day cooldown: take the newest release that is at least 7 days old.
2. Find the new value with the command in the table and change every place the table names.
3. Where the project publishes attestations, verify the file you downloaded: `gh attestation verify <file> --repo <owner>/<repo>`.
4. Re-run the tool's command and triage whatever is new. After a Foundry bump, also run `npm run gas:snapshot` and review the JSON diff, since a new forge can change gas.

| Pin | Every place it lives | New value from |
|---|---|---|
| Foundry | The `ADD` line in the Dockerfile's `fetch` stage (URL and `--checksum`), `FOUNDRY_VERSION` in `ci.yml` and `nightly.yml`, the `foundryup --install` line in `README.md` | `gh api repos/foundry-rs/foundry/releases/tags/<tag> --jq '.assets[]\|.name+" "+.digest'` |
| uv, Echidna, Bitwuzla, Medusa, Java | One `ADD` line each in the Dockerfile | The same `gh api` call on `astral-sh/uv`, `crytic/echidna`, `bitwuzla/bitwuzla`, `crytic/medusa` or `adoptium/temurin21-binaries` |
| solc | `solc` in `foundry.toml`, the pragma of every Solidity file (`git grep -l "pragma solidity 0.8.39" -- "*.sol"`), the `ADD` line of the Dockerfile's `certora` target, `"solc"` in `certora/confs/*.conf` | `curl -fsSL https://binaries.soliditylang.org/linux-amd64/list.json` |
| EVM version | `evm_version` in `foundry.toml`, `"solc_evm_version"` in `certora/confs/*.conf` | Try the name with `forge build --evm-version <name>`, change both places, then run `npm run check` and `npm run certora -- --compilation_steps_only` |
| Python | `uv python install 3.13` and both `uv venv --python 3.13` lines in the Dockerfile, the compile command in both `.in` files, both lock headers | `docker compose run --rm tools uv python list 3.13` |
| Python tools | `.devcontainer/requirements.in`, `.devcontainer/requirements-certora.in` and their locks | The compile command below |
| Base images | The two `FROM <image>@sha256:` lines in the Dockerfile | `docker buildx imagetools inspect <image>:<tag>` |
| GitHub Actions | Every `uses: <action>@<sha> # <tag>` in both workflows | `gh api repos/<owner>/<repo>/commits/<tag> --jq .sha` |
| forge-std, Chimera | `lib/<dep>` and `foundry.lock` | The steps under [Submodules and foundry.lock](#submodules-and-foundrylock) |

A solc mismatch fails at compile time, because every pragma is exact. An EVM version that differs between `foundry.toml` and a conf fails silently, so change both in one commit.

For a Python tool, change its `==` line in the `.in` file and recompile the lock. The command runs inside `.devcontainer/`, so the `# via` comments stay stable:

```sh
docker compose run --rm tools sh -c 'cd .devcontainer && uv pip compile --universal --generate-hashes --python-version 3.13 --output-file requirements.txt requirements.in'
```

For certora-cli, end the command with `requirements-certora.txt requirements-certora.in`. The next tool run rebuilds the image from the new lock. A certora-cli bump also needs the nightly run described under [Certora](#certora).

## forge lint

`npm run lint` runs Foundry's built-in linter as `forge lint -D warnings` and fails on any warning. The `pre-commit` hook and `npm run check` run the same command.

It catches source-level mistakes such as divide-before-multiply, not protocol logic. `[lint] ignore = ["test/**"]` in `foundry.toml` skips the tests, because the attacker mocks and the Chimera harness use flagged patterns.

Fix a finding or suppress that one line with `// forge-lint: disable-next-line(<id>) -- <reason>`. The vault's only suppression is `missing-zero-check` on `transferOwnership`, where `address(0)` cancels a pending transfer. New forge releases can add lints, so run `npm run lint` after every Foundry bump.

## Slither

`npm run slither` runs Slither on `src/` with `slither.config.json` in the container. In CI the `slither` job writes SARIF and the `upload-sarif` job sends it to code scanning under category `slither`. With `fail_on: "low"` any finding of low severity or above fails the run.

Add new tool-output or vendored directories to `filter_paths` in `slither.config.json`. Keep accepted findings out of the config. Slither logs any unknown key to stderr and that line breaks Medusa, which parses Slither's output as JSON.

To triage a finding, fix the code or put `// slither-disable-next-line <detector> -- <reason>` above the line (a `slither-disable-start`/`-end` region when that line is taken) and add a row below. Every `next-line` and `start` marker needs its reason: `grep -rnE "slither-disable-(next-line|start)" src script | grep -vc -- "-- "` must print 0. The two vault suppressions go with the vault, so do not copy them into protocol code.

### Accepted findings

| Detector | Location | Reason |
|---|---|---|
| `missing-zero-check` (Low) | `src/SampleVault.sol` `transferOwnership(address)`, in a `slither-disable-start/-end` region | `address(0)` is the documented way to cancel a pending transfer. forge lint has the matching `missing-zero-check` suppression. |
| `low-level-calls` (Informational) | `src/SampleVault.sol` `withdraw(uint256)`, `slither-disable-next-line` | The low-level call is the ETH payout. It runs after checks and effects. A failed transfer reverts with `EthTransferFailed`. |

Echidna and Medusa also compile through crytic-compile, so a bump to it touches all three tools. After one, run `npm run slither`, `npm run echidna:verify` and a short `npm run medusa -- --timeout 120`. Never run two of them at once in one checkout, because crytic-compile starts with `forge clean`. Every container works on the same mounted checkout, so that holds there too.

## Foundry fuzz and invariants

`npm test` runs these suites under the default profile:

- `test/unit/SampleVault.t.sol` covers every function, revert and event. It also has reentrancy tests with a re-entering receiver and bounded fuzz tests.
- `test/recon/CryticToFoundry.sol` runs the four Chimera properties as invariants, with `targetSelector` limited to the eight handlers.
- `test/recon/ProofsToFoundry.t.sol` runs each Echidna proof body with concrete fuzz inputs.
- `test/script/DeployVault.t.sol` tests the deploy script offline.
- `test/helpers/*.t.sol` self-test the shared helpers. A helper that must fail is called through a harness so the test can expect the revert.

Every profile inherits the fixed seed of `[profile.default.fuzz]`. It seeds the invariant call sequences too, so every local and PR run repeats the same inputs.

`npm run test:deep` (CI `deep` job) runs them under `ci-deep`. With `timeout` set, forge keeps each invariant campaign going for the full 120 s, far past 512 runs. When the contracts change, update the `bound()` ranges and the handler list in `CryticToFoundry`'s `targetSelector`.

The nightly `fuzz` job runs them under `nightly` with a new random seed. That profile raises `max_test_rejects`, which keeps the `vm.assume` calls in `ProofsToFoundry` under forge's reject cap at 100,000 runs.

forge replays any failure saved in `cache/fuzz` or `cache/invariant` before anything else, whatever the seed. To replay a nightly failure, clear them and pass the seed from the job summary:

```bash
rm -rf cache/fuzz cache/invariant
forge test --profile nightly -j 4 --fuzz-seed <seed>
```

- Replay needs the same `-j` as well as the same seed. forge splits the runs across worker threads, so another thread count gives another counterexample. The nightly jobs always pass `-j 4`.
- A PR-tier failure uses the fixed seed. Replay it with `-j` set to the runner's vCPUs: 4 on public-repo runners, 2 on private ones (`forge test -j 4`).
- An invariant run with `timeout` stops on the clock, so the seed alone may not reproduce its failure on another machine. On failure or timeout the job uploads `cache/fuzz` and `cache/invariant` as the `fuzz-failures` artifact. Restore its `invariant` folder to `cache/invariant` and re-run. forge replays the saved call sequence first.
- On a pull-request run, `Commit` in the summary is GitHub's temporary merge commit and `PR head` is the commit on the branch.

One forge 1.10.1 quirk: with `fail_on_revert = true`, a failed `t()` inside a handler shows up as `failed to set up invariant testing environment: call reverted`, without a call sequence. The real reason is on the `{"event":"failure","failure_type":"handler_assertion",...}` line printed just before it.

Ignore forge's warning about the unused `bool` from each `invariant_*`. Medusa needs that value and `t()` already asserts.

## Echidna (fuzzing and verification, with Chimera)

One Chimera harness in `test/recon/` feeds Foundry, Echidna and Medusa. `Setup.sol` holds the vault, three actors with 1000 ether each and the ghost state, while `TargetFunctions.sol` has eight handlers, `Properties.sol` four properties and `Proofs.sol` three proofs with their canaries. Only HEVM cheatcodes work in the harness (`vm` from `@chimera/Hevm.sol`).

`npm run echidna:verify` checks the three `prove_*` functions in `CryticProofs` symbolically. It is a manual run and no CI job gates on it. Each proof has a `check_reach_*` canary with the same body that ends in `t(false, "reach")`. Read the six verdict lines yourself: every proof must report `verified` and every canary `failed!`. Anything else means the proof is not trusted: `passed!` (paths only partly explored), `passing`, a skipped method or a crash. Do not go by the exit code. Echidna exits 1 on a good run because the canaries fail. It also exits 1 when it cannot start, for example with `Given contract "Nope" not found in given file` for a wrong `--contract`.

The proofs are single-transaction scenarios from the post-setup state, not inductive invariants. Those are in the Certora spec. A falsified canary proves only that at least one path reaches the end of the body. Per-branch reachability comes from `ProofsToFoundry`, which runs every proof body on concrete inputs in `forge test`.

A run takes about a minute, mostly compilation and Echidna's Slither printer. `prove_accounting`, the slowest proof, takes about 10 s. If a proof takes more than 30 s, split its scenario into smaller proofs, each with its own canary.

After an Echidna bump, check that the run still fails when `withdraw` honours the pause flag, when a proof body has `precondition(false)` (its canary then comes back `verified`) and when `symExecTimeout` is 1. Bump Bitwuzla together with Echidna, to the version Echidna's own Dockerfile installs.

`npm run echidna:fuzz` runs nightly in assertion mode on `CryticTester`, with its corpus in `echidna-corpus/`. Shrinking a failure can run well past `--timeout`, since `shrinkLimit` is 100,000.

Every new proof needs its canary, because a `prove_X` without a `check_reach_X` may be vacuous. Reset `echidna-corpus/` and `echidna-verify-corpus/` when the ABI or storage layout changes.

## Medusa

Medusa is the second fuzzer on the same harness. `npm run medusa` runs `medusa fuzz --config medusa.json` against `CryticTester`, with property tests for `invariant_*` and assertion tests for the handlers. The nightly `medusa` job keeps its corpus in a cached `medusa-corpus/`.

`medusa.json` cannot hold comments, so its notes are here.

- `targetContractsBalances` is 2^120−1. Medusa takes the ETH for a pranked `call{value: x}` from `CryticTester`, not from the pranked actor as Echidna and Foundry do. Without a balance every deposit fails. 2^128−1 does not work, since the deployer itself only holds 2^128−1.
- `slither.cachePath` is empty, so Medusa never writes `slither_results.json` to the repo root or reuses stale results.
- `enableFFI: false`. Keep it that way in review.

Properties must not read the ETH balance of fuzzer sender addresses, because Medusa inflates them.

Medusa is the reason `evm_version` is `prague`. When a Medusa release supports Osaka, re-run the probe under [EVM version](#evm-version).

Reset `medusa-corpus/` when the ABI or storage layout changes. Keep the entry point named `CryticTester`: `medusa.json`, `package.json` and `foundry.toml` all refer to it.

## Differential fuzzing

`npm run test:diff` runs `test/diff/SampleVaultDiff.t.sol` under the `diff` profile. Each run builds a random sequence of up to 16 operations (deposit, withdraw, owner pause, non-owner pause), with amounts biased towards 0, the exact balance and balance + 1. The test applies the sequence to the vault and records which calls succeeded. One `vm.ffi` call then sends it to the model as `python3 reference-model/vault_model.py <hex>`. Every balance, the total, the ETH held and each call's success must match. A model that ignores the pause flag fails the test.

The ffi command calls `python3`, which in the image is Python 3.13. That is why `npm run test:diff` starts the container. Each run starts Python once, so the `diff` profile keeps the run count low. Locally it uses the fixed seed. The nightly `diff` job uses a random seed and `-j 4`, with the same replay summary as `fuzz`. Its artifact is `diff-failures` and holds only `cache/fuzz`.

The model uses the Python standard library only. When the specification changes, update the model first, then the op encoding in `SampleVaultDiff`. Keep the ffi command a plain `python3 <file> <hex>` when you replace the model. Run `npm run test:diff` once after a uv or Python bump.

ffi is switched on per profile, not per code path, so any test under the `diff` profile can call `vm.ffi`. The only control is review of every change to `foundry.toml` and `test/diff/`. Check three things there: only `[profile.diff]` sets `ffi = true`, `echidna.yaml` and `medusa.json` keep ffi off and nothing but the `test:diff` script turns it on through `--ffi`, `FOUNDRY_FFI`, `DAPP_FFI` or `--profile diff`.

## Math and rounding tests

The template has no math library of its own. Projects use OZ `Math.mulDiv` with an explicit direction, as the README's [Rounding](README.md#rounding) rule asks. `test/helpers/MathHelpers.sol` holds the reference formulas and the rounding asserts. For each formula:

1. Fuzz it against `_mulDivDownRef` or `_mulDivUpRef`. Checked code such as `x * y / d` reverts when the product overflows, so branch on `_mulOverflows(x, y)` and expect `stdError.arithmeticError` there. Call the code through an external harness, because by default `vm.expectRevert` does not catch a revert from an internal call.
2. For `Math.mulDiv`, bound the inputs so the result fits (`x <= d` is enough) and rely on the rounding asserts. It works with a 512-bit product, so it does not revert where the reference overflows.
3. Check every Floor result with `_assertRoundedDown` and every Ceil result with `_assertRoundedUp`. Both compare the full 512-bit product.
4. Check that Ceil minus Floor is 0 or 1. It is 0 only when `mulmod(x, y, d) == 0`.
5. Add the formula to a Python model built on `fractions.Fraction` and compare the two through the `diff` profile, the way `SampleVaultDiff` does. Python integers have no size limit, so the model stays exact where Solidity needs 512 bits.
6. Run `npm run mutation -- src/<math file>.sol`. A survivor in the rounding code points at a missing test. Keep these tests in `test/unit/`, since the `mutation` profile skips `test/helpers/`.
7. At spec freeze, write a Certora rule for each formula's rounding bound and revert condition.

OZ `Math` has no fixed-point `exp`, `ln` or `pow`. For those, use Solady `FixedPointMathLib` or PRBMath.

## Mutation testing

`npm run mutation` is `forge test --profile mutation --mutation-timeout 120 --mutate`. forge generates mutants of `src/` without editing files in place and runs the suite against each one in parallel workers. `npm run mutation -- src/X.sol` limits the run to one file. The nightly `mutation` job only reports: it uploads the log as the `mutation-log` artifact.

forge exits 0 even when mutants survive, so read the `MUTATION TESTING RESULTS` block and not the exit code. Kill each survivor with a better test or add it to [Known equivalent mutants](#known-equivalent-mutants). Compare the survivors with that table after every run.

The vault gives 84 mutants: 81 killed and 3 survivors, all equivalent. The first run also found a real gap. `msg.sender != pending` in `acceptOwnership` mutated to `>` survived, because every test caller had an address above the pending owner. `test_acceptOwnership_revertsWith_Unauthorized_nonPending` now tries callers just below and just above it.

The workers use the system temp directory, where a crashed run leaves `forge_mutation_*` directories behind. Delete them.

## Certora

`npm run certora` runs `certoraRun certora/confs/SampleVault.conf` in the image's `certora` target, which adds Java 21, certora-cli and solc 0.8.39 to the tools. The conf names the compiler (`"solc"`) and the EVM version (`"solc_evm_version"`). Both have to match `foundry.toml`. Each further conf needs its own `certora:<name>` script and CI step.

**Every real run uploads the sources and the spec to Certora's cloud.** Do not run it on code you may not share with Certora.

Without `CERTORAKEY`, `npm run certora` compiles the contract and then stops with `The environment variable CERTORAKEY does not contain a Certora key.` and exit 1. `npm run certora -- --compilation_steps_only` needs no key. It checks solc, the conf and the spec. A broken rule fails it with a typechecker error. CI runs that form with a notice when the key is missing.

To save prover quota, CI runs it on the nightly schedule, on manual dispatch and on pull requests that touch `src/`, `certora/`, `foundry.toml` or the Certora image. Test a certora-cli bump with `gh workflow run nightly.yml --ref <branch>` before merging. certoraRun does not run natively on Windows: it rejects the svm solc (no `.exe` suffix) and then fails on Windows paths. The container avoids both.

`certora/specs/SampleVault.spec` has two inductive invariants (`totalEqualsSum`, `solvency`) and three rules (`withdrawDecreasesExactly`, `onlyOwnerChangesPause`, `pauseDoesNotChangeWithdrawOutcome`). The spec header and the `preserved` blocks state the assumptions behind the results, `optimistic_fallback` among them.

**certora-cli 8.21.0 verifies both invariants and all three rules.** Run it again after any change to the vault or the spec.

## zizmor

zizmor audits `.github/workflows/*.yml` for unpinned actions, template injection and persisted credentials. `npm run zizmor` runs it in the container. With `GH_TOKEN` set it also runs the online audits (impostor commits, ref confusion, known-vulnerable actions), as the PR-tier `zizmor` job does. Without a token those are skipped.

Fix findings in the workflows. A suppression goes in `.github/zizmor.yml` with its reason.

## Known equivalent mutants

Survivors no test can kill, because the mutant behaves exactly like the original. After a run, compare the survivors in the results block with this table.

| Location | Mutation | Why it is equivalent |
|---|---|---|
| `src/SampleVault.sol:23` | `initialPendingOwner == address(0)` → `initialPendingOwner <= address(0)` | No address is below `address(0)`. |
| `src/SampleVault.sol:31` | `msg.value == 0` → `msg.value <= 0` | `msg.value` is unsigned. |
| `src/SampleVault.sol:41` | `amount == 0` → `amount <= 0` | `amount` is a `uint256`. |

## EVM version

`foundry.toml` pins `evm_version = "prague"`, the newest fork that Slither, Echidna (fuzzing and verification), Medusa and Certora all handle. Checked 2026-12-09 with an Osaka probe (`CLZ`) and a Prague probe (`TSTORE`, `TLOAD`, `MCOPY`): Prague passed in every tool, the Certora compile step included. Medusa v1.5.1 failed on Osaka. It reported `invalid opcode: opcode 0x1e not defined` and still passed an assertion test whose call had reverted on `CLZ`.

The probes are not committed. To re-run the check, build one throwaway contract that runs `clz` under `osaka` and one that uses a `transient` variable and `mcopy` under `prague`, each with an assertion handler. Run Slither, both Echidna modes, Medusa and the Certora compile step on each. The handler must pass everywhere.

L2s often trail mainnet forks. For an L2, set `evm_version` to the newest fork the chain supports and re-run every tool.

## Deploy-script checks

A wrong `safe` with code passes the code check, but nobody can call `acceptOwnership()` through it. The vault never gets an owner. The shipped mainnet and Sepolia configs use such an address, the Safe v1.4.1 singleton. It has code but no owners.

Every check that runs before a broadcast or after the deploy is a custom error declared at the top of `script/DeployVault.s.sol`: `UnknownOwnerMode`, `PlaceholderSafe`, `ChainIdMismatch`, `SafeIsZeroAddress`, `SafeHasNoCode`, `NotASafeWallet`, `DeployerIsSafe`, `DeployerModeOnMainnet` and `PostDeployCheckFailed()`. `run()` and the functions below it show when each one fires. `PlaceholderSafe` fires only when the run broadcasts or resumes, so a dry run with a shipped config passes it.

Flipping only the placeholder flag on a shipped config still fails, because the singleton reports no owners. The Safe-shape check is only a typo guard, not authentication. Any contract that answers `getThreshold()` and `getOwners()` that way passes it.

## Submodules and foundry.lock

`forge build --locked` breaks in CI after a `forge install` on Windows. Windows forge writes the new `foundry.lock` entry as `"lib\\<dep>"`, which Linux forge does not match to `lib/<dep>`. Change submodules and `foundry.lock` from Linux, WSL or the Dev Container. Read the `foundry.lock` diff for a backslash key before you commit.

forge-std and Chimera are git submodules. To move one to a release tag, run `git -C lib/<dep> fetch --tags origin` and then `forge install <dep>@<tag>`. A gitlink that moves without `foundry.lock` makes `forge build --locked` fail.

`forge install <dep>@<tag>` over an existing submodule fails with `Tag ... not found` when the local clone has not fetched that tag. On the way out it also removes `lib/<dep>` from the worktree. To recover, run `git submodule update --init lib/<dep>` and `git -C lib/<dep> fetch --tags origin`, then install again.

`forge install` refuses with `target or .gitmodules has existing changes` when `.git/config` still has a `submodule.lib/<dep>` section. Remove it with `git config --remove-section submodule.lib/<dep>`.
