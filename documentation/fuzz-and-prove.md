# Fuzzing and proofs

Fuzz first. A proof comes later and only for simple logic, see [Fuzz or prove](testing.md#fuzz-or-prove).

Foundry, Echidna and Medusa share the handlers and invariants in `test/recon/`. A handler is a function that calls the contract with random values. `Setup.sol` deploys the vault and three actors, `TargetFunctions.sol` holds the handlers, `Properties.sol` the invariants and `Proofs.sol` the proofs.

## Adding a contract

1. Deploy it in `setup()` in `test/recon/Setup.sol`.
2. Add its handlers to `test/recon/TargetFunctions.sol`, or put them in a file of their own next to it. A handler must not revert, or the Foundry run fails.
3. A file of its own needs to be inherited in `CryticTester` for Echidna and Medusa, and in `CryticToFoundry` for Foundry. Foundry also needs each handler in the selector list of `CryticToFoundry` and skips the ones that are missing.
4. Inherit its proofs, if they are in a file of their own, in `CryticProofs`. Otherwise `npm run echidna:verify` doesn't run them.
5. Import `vm` from `@chimera/Hevm.sol`, not from forge-std. Foundry's other cheatcodes don't work here.

Keep the entry point named `CryticTester`: `medusa.json` and `package.json` call it by name. `npm run echidna:verify` finds proofs only in files named `Crytic*Proofs.sol`.

## Echidna fuzzing

`npm run echidna:fuzz` runs for 30 minutes. For a quick look use `npm run echidna:fuzz -- --timeout 300`, which stops after 5. It can run longer after a failure, while Echidna looks for a shorter way to trigger it.

npm passes everything after `--` on to Echidna. In PowerShell write it with quotes: `'--'`.

If your machine has 8 cores or more, use `npm run echidna:fuzz -- --workers 8`. Echidna then makes about 50% more calls in the same time.

## Medusa

`npm run medusa` also runs for 30 minutes and takes the same `--timeout` and `--workers`.

Don't read the ETH balance of a sender address in an invariant. Medusa gives those addresses extra ETH.

`medusa.json` can't hold comments, so its notes are here:

- `targetContractsBalances` is `2**120 - 1`. Medusa takes the ETH for a call with value from `CryticTester`, not from the actor that makes it, as Echidna and Foundry do. Without a balance every deposit fails. `2**128 - 1` doesn't work, because the deployer itself holds only that much.
- `slither.cachePath` is empty, so Medusa never writes `slither_results.json` into the repo or uses old results.
- `enableFFI` stays `false`.

## The long run

`npm run campaign` runs the Foundry tests with 2,500,000 runs per fuzz test, then Medusa with 10 million calls and then the full [mutation run](mutation.md). If one of them fails, the rest doesn't run. For the sample vault it takes about 45 minutes on a PC with 16 threads.

- Every run gives the Foundry tests a new random seed. To repeat a failure, use the command that the script prints after `Replay:`.
- It takes no flags.

## Proofs

Run `npm run echidna:verify` yourself, because no CI job runs it. It checks every `prove_*` function in every `Crytic*Proofs` contract, each in a run of its own. It takes 3 minutes at most, and 5 once there are more than 5 proofs. To check one contract, name it: `npm run echidna:verify -- CryticProofs`.

A proof can pass without checking anything, for example when its `precondition` rules out every input. To catch that, each proof has a canary: a copy named `check_reach_*` with one more line at the end, `t(false, "reach")`, which fails as soon as it runs. If the canary fails, Echidna got to the end of the proof. If it passes, the end was never reached.

- A proof should read `verified` and its canary `failed!`. With any other result the proof doesn't count, and the command exits 1.
- Every new proof needs its canary.
- If a proof runs out of time, make it smaller or turn it into a fuzz test. Don't raise the limit. `PROOF_SECONDS=10` lowers it, to see how close a proof is.

A proof starts from the state after `setup()` and runs one transaction. Invariants over many transactions belong in the Certora spec. Each proof body also runs with random inputs in `forge test`, through `test/recon/ProofsToFoundry.t.sol`.

## Certora

`npm run certora` checks the vault against `certora/specs/SampleVault.spec`. Run it after any change to either of them. The spec has two invariants, `totalEqualsSum` and `solvency`, and three rules. Its header and `preserved` blocks list what it assumes, such as `optimistic_fallback` for the ETH payout.

**Every run uploads the sources and the spec to Certora's cloud.** Don't run it on code you may not share with Certora.

Your Certora API key goes into `.env` as `CERTORAKEY`. Without a key, `npm run certora` runs only the compile step, which still tells you whether the contract and the spec compile.

`certoraRun` doesn't work on Windows outside Docker, so always start it through `npm run certora`. Each new conf needs its own `certora:<name>` script and its own call in `.github/scripts/certora.sh` and in the `certora-compile` and `certora-nightly` jobs.

## If something goes wrong

- Saved inputs stop fitting when a function signature or the storage layout changes. Delete `echidna-corpus/` and `medusa-corpus/`, then run again.
- A line the fuzzers don't reach needs a new handler or start value. If that doesn't help, try `npm run echidna:fuzz -- --sym-exec true`. Echidna then also uses a solver, which works out the inputs that lead to a line instead of guessing them. The run makes far fewer calls.
