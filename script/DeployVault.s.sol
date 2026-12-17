// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { Script, console } from "forge-std/Script.sol";
import { VmSafe } from "forge-std/Vm.sol";
import { SampleVault } from "../src/SampleVault.sol";

enum OwnerMode {
    Safe,
    Deployer
}

struct DeployConfig {
    uint256 chainId;
    OwnerMode ownerMode;
    address safe;
    bool requireSafeCode;
    bool placeholder;
}

interface ISafeShape {
    function getThreshold() external view returns (uint256);
    function getOwners() external view returns (address[] memory);
}

contract DeployVault is Script {
    /// @notice Thrown on broadcast or resume while the config holds the placeholder Safe
    error PlaceholderSafe(address safe);
    error SafeIsZeroAddress();
    /// @notice Thrown by parseConfig when `owner = "safe"` and `safe` is missing or empty
    error SafeNotSet();
    error ChainIdMismatch(uint256 configured, uint256 actual);
    error SafeHasNoCode(address safe);
    error NotASafeWallet(address safe);
    error DeployerIsSafe(address deployer);
    error PostDeployCheckFailed();
    error UnknownOwnerMode(string owner);
    error DeployerModeOnMainnet();

    /// @notice Deploys the vault with `script/config/<block.chainid>.toml`
    /// @return vault The new vault. In Safe mode the Safe still has to call `acceptOwnership()`
    function run() external returns (SampleVault vault) {
        return deploy(loadConfig());
    }

    function loadConfig() public view returns (DeployConfig memory cfg) {
        string memory path = string.concat(vm.projectRoot(), "/script/config/", vm.toString(block.chainid), ".toml");
        return parseConfig(vm.readFile(path));
    }

    function parseConfig(string memory toml) public view returns (DeployConfig memory cfg) {
        cfg.chainId = vm.parseTomlUint(toml, ".chain_id");
        if (vm.keyExistsToml(toml, ".owner")) {
            string memory owner = vm.parseTomlString(toml, ".owner");
            bytes32 ownerHash = keccak256(bytes(owner));
            if (ownerHash == keccak256("deployer")) cfg.ownerMode = OwnerMode.Deployer;
            else if (ownerHash != keccak256("safe")) revert UnknownOwnerMode(owner);
        }
        if (cfg.ownerMode == OwnerMode.Safe) {
            if (!vm.keyExistsToml(toml, ".safe") || bytes(vm.parseTomlString(toml, ".safe")).length == 0) {
                revert SafeNotSet();
            }
            cfg.safe = vm.parseTomlAddress(toml, ".safe");
        }
        cfg.requireSafeCode = vm.parseTomlBool(toml, ".require_safe_code");
        cfg.placeholder = vm.parseTomlBool(toml, ".placeholder");
    }

    function deploy(DeployConfig memory cfg) public returns (SampleVault vault) {
        if (cfg.ownerMode == OwnerMode.Deployer) return _deployOwnedByDeployer(cfg);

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

    /// @dev Skips the Safe checks. The broadcaster is nominated and accepts in the same broadcast
    function _deployOwnedByDeployer(DeployConfig memory cfg) internal returns (SampleVault vault) {
        if (block.chainid == 1) revert DeployerModeOnMainnet();
        if (cfg.chainId != block.chainid) revert ChainIdMismatch(cfg.chainId, block.chainid);

        vm.startBroadcast();
        (, address broadcaster,) = vm.readCallers();
        vault = new SampleVault(broadcaster);
        vault.acceptOwnership();
        vm.stopBroadcast();

        if (vault.owner() != broadcaster || vault.pendingOwner() != address(0)) revert PostDeployCheckFailed();
        console.log("Vault", address(vault), "is owned by the deployer", broadcaster);
        console.log(
            "To move it to a Safe: transferOwnership(safe) from the deployer, then acceptOwnership() from the Safe"
        );
    }

    /// @dev A Safe has `getThreshold() >= 1` and a non-empty `getOwners()`. The Safe v1.4.1 singleton has code
    /// but no owners and fails here (see `test_deploy_revertsWith_NotASafeWallet_realSingleton`)
    function _checkSafeShape(address safe) internal view {
        (bool thresholdOk, bytes memory threshold) = safe.staticcall(abi.encodeCall(ISafeShape.getThreshold, ()));
        (bool ownersOk, bytes memory owners) = safe.staticcall(abi.encodeCall(ISafeShape.getOwners, ()));
        if (!thresholdOk || !ownersOk || threshold.length < 32 || owners.length < 64) revert NotASafeWallet(safe);
        if (abi.decode(threshold, (uint256)) == 0 || abi.decode(owners, (address[])).length == 0) {
            revert NotASafeWallet(safe);
        }
    }
}
