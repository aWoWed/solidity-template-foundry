# Static analysis

These tools read the code without running it. forge lint and Slither check the contracts. zizmor checks the GitHub workflows. shellcheck checks their scripts.

## forge lint

`npm run lint` fails on any warning. The commit hook and `npm run check` run it too. It finds mistakes such as dividing before multiplying, but not errors in the contract logic. It doesn't check `test/`, because the attacker mocks and the Chimera harness use patterns it flags.

Fix what it finds. If a finding has to stay, allow it for that one line and say why:

```solidity
// forge-lint: disable-next-line(<id>) -- <reason>
```

New Foundry releases can add lints, so run `npm run lint` after every Foundry bump.

## Slither

`npm run slither` checks `src/` and fails on any finding of low severity or above.

Fix what it finds. If a finding has to stay, put this above the line and add a row to the table below:

```solidity
// slither-disable-next-line <detector> -- <reason>
```

- If the line above already holds a comment, put `slither-disable-start` and `slither-disable-end` around the code instead.
- Every exception needs its reason. This prints 0 when they all have one: `grep -rnE "slither-disable-(next-line|start)" src script | grep -vc -- "-- "`.
- Don't copy the two exceptions of the vault into your own contracts.
- Don't list accepted findings in `slither.config.json`. A key there that Slither doesn't know breaks Medusa.
- Add new folders with generated or third-party code to `filter_paths` in `slither.config.json`, separated by `|`. Slither skips them.

In CI the `slither` job writes its report as SARIF, and the `upload-sarif` job sends it to GitHub code scanning.

### Accepted findings

| Detector | Location | Reason |
|---|---|---|
| `missing-zero-check` (Low) | `transferOwnership(address)` in `src/SampleVault.sol` | `address(0)` is the documented way to cancel a pending transfer. The same finding is allowed for forge lint. |
| `low-level-calls` (Informational) | `withdraw(uint256)` in `src/SampleVault.sol` | The low-level call pays out the ETH. It runs after the checks and the balance change. A failed transfer reverts with `EthTransferFailed`. |

## zizmor

`npm run zizmor` checks the files in `.github/` for unpinned actions, untrusted input in commands and credentials left in the checkout. Fix what it finds in the workflow. If a finding has to stay, create `.github/zizmor.yml` and list it there with its reason.

Some of its checks need GitHub access. CI runs them, while a local run skips them unless `GH_TOKEN` is set.

## shellcheck

`shellcheck .github/scripts/*.sh` checks the shell scripts that the workflows call and fails on any finding. Fix what it finds. If a finding has to stay, put this above the command in the script:

```sh
# shellcheck disable=<code> # <reason>
```

shellcheck isn't in the Docker image, so install it to run it yourself. On Windows, run it in Git Bash, because PowerShell doesn't expand `*.sh`.

CI runs it in the `zizmor` job with the version on GitHub's runner. When GitHub updates that version, the job can fail on a script that nobody changed.

## If something goes wrong

Run only one of Slither, Echidna and Medusa at a time in one checkout. Each of them starts with `forge clean`, which deletes the files that another one is using.
