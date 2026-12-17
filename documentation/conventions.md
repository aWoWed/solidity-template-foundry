# Conventions

`npm run check` covers format, lint, tests and gas. Everything below is up to you and your reviewer.

## Contracts

- Use the exact pragma `0.8.39`, the same as `solc` in `foundry.toml`.
- Contracts go in `src/` and their interfaces in `src/interfaces/`. Add `src/libraries/` and `src/types/` only when a project needs them.
- Every action that moves funds, changes a setting or changes a role emits an event.
- No assembly and no `unchecked` in `src/`. An exception needs its reason in a comment and a fuzz test against a plain Solidity version.
- Every setting has a lowest and a highest allowed value. The contract checks both and the docs explain them.
- Keep inheritance flat: the interface, plus a base contract only when two contracts share it.
- Handing over a role takes two steps: propose, then accept.
- Every multiply-divide states its rounding direction and rounds in the contract's favour, see [Rounding](#rounding).
- No proxies and no initializers. A change in behaviour is a new deployment.
- Use custom errors, not revert strings. If numbers explain the error, pass them along: `InsufficientBalance(requested, available)`.

## Names, numbers and tests

- Use full words in names. A loop counter can be `i`.
- Private and internal names in `src/`, `script/` and the helper contracts in `test/helpers/` start with `_`.
- Put numbers in named constants, such as `WAD` for `1e18`.
- Amounts have 18 decimals. If one doesn't, its name says so: `amountInToken`.
- Name a test `test_<function>_<behaviour>`, or `test_<function>_revertsWith_<Error>` for a revert, with an optional `_<condition>` at the end. `<Error>` is the custom error, or the `stdError` name of a panic. Fuzz tests start with `testFuzz_` instead. The Chimera names `invariant_*` and `testFuzz_prove_*` keep their form.
- Test one behaviour at a time.
- `test/setup/BaseTest.sol` holds the shared actors, their labels, the funding amount and the helpers. `test/setup/VaultFixture.sol` deploys the vault and funds the actors. Vault tests inherit the fixture. Tests that deploy their own contracts or run on a fork inherit `BaseTest`.
- Each helper in `test/helpers/` has a test of its own in a `.t.sol` file next to it.
- If no rule here covers your case, do it the way the other files in that folder do.

## Comments

- Comment only what the code can't say, such as a reason or a required order of steps.
- Every external and public function in `src/` gets NatSpec in plain words. For a contract, write it on the interface and use `@inheritdoc`. In a library it goes on the function itself. In `script/` NatSpec is optional and covers `run()` and the checks that aren't obvious.
- A lint exception carries its reason: `// forge-lint: disable-next-line(<id>) -- <reason>`.

## Secrets

The repo stores no secrets. Don't put a private key in any file here, not even in `.env`. Sign with an encrypted keystore (`--account`) or a hardware wallet (`--ledger`), as [deploy.md](deploy.md) shows.

`.env` holds your local RPC URLs and the Etherscan and Certora API keys. git ignores it.

## Rounding

Every multiply-divide states its rounding direction. With OpenZeppelin that is `Math.mulDiv(x, y, d, Math.Rounding.Floor)` or `Math.mulDiv(x, y, d, Math.Rounding.Ceil)`. A bare `x * y / d` always rounds down and reverts when `x * y` overflows, even if the result would fit. The template doesn't install OpenZeppelin.

Round in the contract's favour: what a user receives rounds down, and what a user pays or gives up rounds up. Rounding then never moves value from the contract to a user.

Keep a table of your rounded operations here. The rows below are generic ERC-4626-style examples to replace with your own.

| Operation | Formula | Direction | Favours |
|---|---|---|---|
| `deposit`: shares minted for `assets` | `assets * totalSupply / totalAssets` | Floor | vault |
| `mint`: assets charged for `shares` | `shares * totalAssets / totalSupply` | Ceil | vault |
| `withdraw`: shares burned for `assets` | `assets * totalSupply / totalAssets` | Ceil | vault |
| `redeem`: assets paid for `shares` | `shares * totalAssets / totalSupply` | Floor | vault |

If a row has to favour the user, write down why under the table. [Math and rounding tests](testing.md#math-and-rounding-tests) shows how to test each row.
