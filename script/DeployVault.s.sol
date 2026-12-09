// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { Script, console } from "forge-std/Script.sol";
import { VmSafe } from "forge-std/Vm.sol";
import { SampleVault } from "../src/SampleVault.sol";

struct DeployConfig {
    uint256 chainId;
    address safe;
    bool requireSafeCode;
    bool placeholder;
}

interface ISafeShape {
    function getThreshold() external view returns (uint256);
    function getOwners() external view returns (address[] memory);
}

/// @title DeployVault
/// @notice Deploys SampleVault with a Safe as pending owner. It never reads a key: the signer comes from the
///         command line (`--account`, `--ledger` or `--unlocked --sender` on Anvil).
///         After the deploy, the Safe must call `acceptOwnership()` in its own transaction.
contract DeployVault is Script {
    /// @notice Thrown on broadcast or resume while the config holds the placeholder Safe
    error PlaceholderSafe(address safe);
    error SafeIsZeroAddress();
    error ChainIdMismatch(uint256 configured, uint256 actual);
    error SafeHasNoCode(address safe);
    error NotASafeWallet(address safe);
    error DeployerIsSafe(address deployer);
    /// @notice The new vault's pending owner is not the configured Safe.
    error PostDeployCheckFailed();

    /// @notice Deploys the vault with `script/config/<block.chainid>.toml`
    /// @return vault The new vault. Its Safe still has to call `acceptOwnership()`.
    function run() external returns (SampleVault vault) {
        return deploy(loadConfig());
    }

    function loadConfig() public view returns (DeployConfig memory cfg) {
        string memory path = string.concat(vm.projectRoot(), "/script/config/", vm.toString(block.chainid), ".toml");
        string memory toml = vm.readFile(path);
        cfg.chainId = vm.parseTomlUint(toml, ".chain_id");
        cfg.safe = vm.parseTomlAddress(toml, ".safe");
        cfg.requireSafeCode = vm.parseTomlBool(toml, ".require_safe_code");
        cfg.placeholder = vm.parseTomlBool(toml, ".placeholder");
    }

    /// @notice Checks `cfg`, deploys the vault from the broadcasting account and checks its pending owner.
    function deploy(DeployConfig memory cfg) public returns (SampleVault vault) {
        bool broadcasting =
            vm.isContext(VmSafe.ForgeContext.ScriptBroadcast) || vm.isContext(VmSafe.ForgeContext.ScriptResume);
        if (cfg.placeholder && broadcasting) revert PlaceholderSafe(cfg.safe);
        if (cfg.chainId != block.chainid) revert ChainIdMismatch(cfg.chainId, block.chainid);
        if (cfg.safe == address(0)) revert SafeIsZeroAddress();
        if (cfg.requireSafeCode) {
            if (cfg.safe.code.length == 0) revert SafeHasNoCode(cfg.safe);
            if (!cfg.placeholder) _checkSafeShape(cfg.safe);
        }

        vm.startBroadcast();
        (, address broadcaster,) = vm.readCallers();
        if (broadcaster == cfg.safe) {
            vm.stopBroadcast();
            revert DeployerIsSafe(broadcaster);
        }
        vault = new SampleVault(cfg.safe);
        vm.stopBroadcast();

        if (vault.pendingOwner() != cfg.safe) revert PostDeployCheckFailed();
        console.log("Safe must call acceptOwnership() on", address(vault));
    }

    /// @dev A Safe has `getThreshold() >= 1` and a non-empty `getOwners()`. The shipped placeholder is the
    /// Safe singleton, which has no owners and fails here
    function _checkSafeShape(address safe) internal view {
        (bool thresholdOk, bytes memory threshold) = safe.staticcall(abi.encodeCall(ISafeShape.getThreshold, ()));
        (bool ownersOk, bytes memory owners) = safe.staticcall(abi.encodeCall(ISafeShape.getOwners, ()));
        if (!thresholdOk || !ownersOk || threshold.length < 32 || owners.length < 64) revert NotASafeWallet(safe);
        if (abi.decode(threshold, (uint256)) == 0 || abi.decode(owners, (address[])).length == 0) {
            revert NotASafeWallet(safe);
        }
    }
}
