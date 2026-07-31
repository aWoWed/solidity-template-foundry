# Solidity Template (Foundry)

A Foundry-based Solidity project template, ported from the tooling conventions of
[aWoWed/solidity-template](https://github.com/aWoWed/solidity-template) (a Hardhat-based template) to
[Foundry](https://book.getfoundry.sh/).

The project comes with a sample `Greeter` contract, a Foundry test suite (unit + fuzz), a deployment script, and
code-quality tooling in the spirit of the original: Solhint, Prettier (for JSON/YAML/Markdown), commitlint, Husky
hooks, and CI. Solidity itself is formatted with `forge fmt`, not Prettier.

## Foundry

**Foundry is a blazing fast, portable and modular toolkit for Ethereum application development written in Rust.**

Foundry consists of:

- **Forge**: Ethereum testing framework (like Truffle, Hardhat and DappTools).
- **Cast**: Swiss army knife for interacting with EVM smart contracts, sending transactions and getting chain data.
- **Anvil**: Local Ethereum node, akin to Ganache, Hardhat Network.
- **Chisel**: Fast, utilitarian, and verbose solidity REPL.

Documentation: https://book.getfoundry.sh/

## Getting started

```shell
git clone <this-repo>
cd solidity-template-foundry
forge install
npm install
cp .env.example .env
```

Fill in `.env` with your own values (RPC URLs, `PRIVATE_KEY`, `ETHERSCAN_API_KEY`). Never commit a real `.env`.

## Usage

### Build

```shell
forge build
```

For faster local iteration (optimizer off), use the `lite` profile:

```shell
FOUNDRY_PROFILE=lite forge build
```

### Test

```shell
forge test -vvv
```

### Fuzz / gas report

```shell
forge test --gas-report
```

### Coverage

```shell
forge coverage
```

### Format

```shell
forge fmt          # write
forge fmt --check  # check only
```

### Lint (Solhint)

```shell
npm run lint:sol
npm run lint:sol:fix
```

### Local node

```shell
anvil
```

### Deploy

Deploy `Greeter` to a local Anvil node:

```shell
forge script script/Greeter.s.sol --rpc-url http://127.0.0.1:8545 --broadcast
```

Deploy to a live network (e.g. Sepolia) and verify on Etherscan, reading `PRIVATE_KEY`, `SEPOLIA_RPC_URL`, and
`ETHERSCAN_API_KEY` from `.env`:

```shell
forge script script/Greeter.s.sol \
  --rpc-url sepolia \
  --broadcast \
  --verify
```

Set `GREETING` in `.env` to customize the constructor argument; it defaults to `Hello world!` if unset.

Prefer not to put a raw private key in `.env`? Import it into Foundry's encrypted keystore once
(`cast wallet import deployer --interactive`) and swap `--private-key`/`PRIVATE_KEY` usage for `--account deployer`
on `forge script`/`cast send` — see the [Foundry Book](https://book.getfoundry.sh/reference/cli/cast/wallet/import).

### Verify an already-deployed contract

```shell
forge verify-contract <DEPLOYED_CONTRACT_ADDRESS> src/Greeter.sol:Greeter \
  --chain sepolia \
  --constructor-args $(cast abi-encode "constructor(string)" "Hello world!")
```

### Cast

```shell
cast <subcommand>
```

### Help

```shell
forge --help
anvil --help
cast --help
```

## Code quality tooling

| Tool           | Purpose                                  |
| -------------- | ---------------------------------------- |
| `forge fmt`    | Solidity formatting (built into Foundry) |
| Solhint        | Solidity linting (`.solhint.json`)       |
| Prettier       | Formatting for JSON/YAML/Markdown        |
| commitlint     | Conventional commit message enforcement  |
| Husky          | Git hooks (`pre-commit`, `commit-msg`)   |
| GitHub Actions | CI: build, test, format check, lint      |

## Project structure

```
src/       Contracts
test/      Foundry tests (forge-std Test)
script/    Deployment scripts (forge-std Script)
lib/       Dependencies (forge-std, installed via `forge install`)
```

## License

MIT
