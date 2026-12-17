# Mutation testing

Mutation testing checks the tests. forge copies `src/`, makes one small change in each copy and runs the tests on it. Such a changed copy is called a mutant. If no test fails, the mutant survived, which often means that a test is missing.

## Running it

`npm run mutation` goes through all of `src/`. For one file use `npm run mutation -- src/X.sol`. Your own files stay as they are.

On Windows `npm run mutation:docker` takes less than half the time, because it runs the same command on the container's own disk. Write the path with `/`, as in `npm run mutation:docker -- src/X.sol`. It keeps no results between runs, so each run starts from scratch.

1. Read the `MUTATION TESTING RESULTS` block. The command exits 0 even when mutants survive.
2. Compare the survivors with the table below.
3. Write a test that catches each new one. If no test can, add it to the table.

An example from the vault: `!=` changed to `>` in `acceptOwnership` survived, because every caller in the tests had a higher address than the pending owner. `test_acceptOwnership_revertsWith_Unauthorized_nonPending` now tries one caller just below and one just above it.

The nightly `mutation` job runs the same command. Survivors don't fail it, and its log is kept as the `mutation-log` artifact.

## Known equivalent mutants

No test can catch these, because the changed code behaves exactly like the original.

| Location | Original | Mutant | Why it is equivalent |
|---|---|---|---|
| `src/SampleVault.sol:23` | `initialPendingOwner == address(0)` | `initialPendingOwner <= address(0)` | No address is below `address(0)`. |
| `src/SampleVault.sol:31` | `msg.value == 0` | `msg.value <= 0` | `msg.value` is unsigned. |
| `src/SampleVault.sol:41` | `amount == 0` | `amount <= 0` | `amount` is a `uint256`. |

## If something goes wrong

A run that crashes leaves `forge_mutation_*` folders in your system's temp folder. Delete them.
