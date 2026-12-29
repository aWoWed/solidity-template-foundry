# Testing

`npm test` runs the unit, fuzz and invariant tests. `npm run test:deep` runs the same tests with many more random inputs. CI runs both on every pull request.

When a contract changes, update its fuzz tests too: the input ranges in `bound()` and the list of handlers. A handler is a function in `test/recon/` that calls the contract with random values. The vault's list is in `test/recon/CryticToFoundry.sol`.

## Fuzz or prove

A fuzz test tries many random inputs. A proof covers every input, but it only works for simple logic. Fuzz first, then prove only what is already fuzzed: who may call, balances that add up, limits or one rounding step.

- Fuzz the whole allowed range of every input. Use `bound` or `%` to bring a value into range. Throw an input away with `vm.assume` or `precondition` only when nothing else works.
- Don't prove math formulas with Echidna. Its solver gets stuck on `sqrt`, on a product of two unknown numbers and on a division by an unknown number. Fuzz the formulas and compare them with a Python model instead, then give each one a Certora rule at spec freeze (step 6 under [Math and rounding tests](#math-and-rounding-tests)).
- A proof doesn't have to prove library code such as OpenZeppelin's `mulDiv` and `sqrt`. It may assume that they are correct, if a comment next to it says so.

## Coverage

This shows how much of `src/` the unit tests reach:

```sh
forge coverage --report summary --no-match-coverage '(test|script|lib)/'
```

The fuzzers write their own reports, to `echidna-corpus/covered.*` and `medusa-corpus/coverage/`. The nightly run keeps them as the artifacts `echidna-coverage` and `medusa-coverage`.

- The unit tests should reach every line of `src/`. So should the nightly Echidna and Medusa runs.
- If the fuzzers miss a line, add a handler that reaches it or change the start state in `setup()`. More time helps only while coverage still grows.
- Read each getter inside a handler too, as `_checkPauseAndOwner` in `test/recon/TargetFunctions.sol` does. Medusa's coverage leaves out the calls that invariants make.
- If a revert sits on the same line as its condition, coverage can't show whether it ran. Check the error in the handler.

## Replaying a failure

For a failure in the nightly `fuzz` job, take the seed from the job summary:

```sh
rm -rf cache/fuzz cache/invariant
forge test --profile nightly -j 4 --fuzz-seed <seed>
```

In PowerShell, delete the two folders with `Remove-Item -Recurse -Force cache/fuzz, cache/invariant`. If you keep them, forge starts with the failures it saved earlier.

Keep `-j 4`. The same failure comes back only with the same seed and the same `-j`.

- **`diff` job:** its summary has its own command.
- **`check` or `deep` job:** the seed is always the same, so run `forge test -j 4` for a public repo and `forge test -j 2` for a private one. GitHub gives the job 4 CPUs in a public repo and 2 in a private one. For the `deep` job add `--profile ci-deep`.
- **Invariant test that doesn't fail again:** download the `fuzz-failures` artifact of the nightly `fuzz` job. Copy its `invariant` folder to `cache/invariant`, then run the command without deleting the cache. The `check` and `deep` jobs have no such artifact.
- **Which commit:** on a pull request, the `fuzz` and `diff` jobs test `Commit`, a temporary merge of your branch (`PR head`) into the base branch. If your branch is behind, merge the base branch into it before you replay.

## Differential fuzzing

`npm run test:diff` gives the same random inputs to the Solidity code and to a Python model of it. Both have to give the same result.

| Solidity | Python model | Test |
|---|---|---|
| `SampleVault` | `reference-model/vault_model.py` | `test/diff/SampleVaultDiff.t.sol` |

The vault test builds a random sequence of up to 16 deposits, withdrawals and pause calls, runs it on the vault and sends it to the model. Every balance, the total, the ETH held and the success of each call must match.

- When the specification changes, update the model first, then its test.
- Use only the Python standard library in a model.
- Each test calls its model with a plain `python3 <file> <hex>`. Keep that form when you add or replace a model.

These tests use ffi, a Foundry setting that lets a test run programs on your machine. Only `[profile.diff]` in `foundry.toml` may turn it on. No tool checks this, so look for it in review when `foundry.toml` or `test/diff/` changes:

- No other profile sets `ffi = true`. It stays off in `echidna.yaml` and `medusa.json`.
- Only the `test:diff` script uses the `diff` profile. Nothing sets `--ffi`, `FOUNDRY_FFI` or `DAPP_FFI`.

## Math and rounding tests

For a new formula:

1. Fuzz it against `_mulDivDownRef` or `_mulDivUpRef` from `test/helpers/MathHelpers.sol`.
   - Plain code such as `x * y / d` reverts when `x * y` overflows. When `_mulOverflows(x, y)` is true, expect `stdError.arithmeticError`.
   - `Math.mulDiv` doesn't revert there. Choose inputs whose result fits, for example `x <= d`.
2. Call internal functions through a small external contract, like `test/mocks/RoundingExample.sol`. Without it `vm.expectRevert` doesn't catch their reverts.
3. Check a result that rounds down with `_assertRoundedDown` and one that rounds up with `_assertRoundedUp`. For the same input, rounding up gives 1 more than rounding down. The two are equal only when `mulmod(x, y, d) == 0`.
4. Add the formula to a Python model and compare the two with `npm run test:diff`. Python integers have no size limit, so the model stays exact where Solidity needs 512 bits.
5. Run `npm run mutation -- src/<math file>.sol`. If a [mutant](mutation.md) in the rounding code survives, a test is missing.
6. At spec freeze, write a Certora rule for the formula's rounding bound and its revert condition.

Keep these tests in `test/unit/`, because the mutation run skips `test/helpers/`. `test/unit/RoundingExample.t.sol` is a small example.

OpenZeppelin has no fixed-point `exp`, `ln` or `pow`. Use Solady's `FixedPointMathLib` or PRBMath for those.

## If something goes wrong

- **`failed to set up invariant testing environment: call reverted`:** a check inside a handler failed. The real reason is on the line just before it, the one with `"failure_type":"handler_assertion"`.
- **Warning about the unused `bool` of an `invariant_*` function:** ignore it. Medusa needs that `bool`.
- **Echidna marks the line that declares a library as not reached:** ignore it.
