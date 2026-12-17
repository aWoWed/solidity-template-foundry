// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { DeployVault, DeployConfig, OwnerMode } from "../../script/DeployVault.s.sol";
import { SampleVault } from "../../src/SampleVault.sol";
import { BaseTest } from "../setup/BaseTest.sol";

// real deploy script on a mainnet fork (archive RPC)
// skipped without MAINNET_RPC_URL, a failure under FORK_REQUIRED=true (CI)
contract DeployVaultForkTest is BaseTest {
    // Safe v1.4.1 singleton (safe-global/safe-deployments v1.4.1/safe.json): has code, not a wallet
    address internal constant SAFE_SINGLETON = 0x41675C099F32341bf84BFc5382aF534df5C7461a;
    uint256 internal constant FORK_BLOCK = 26_590_000;

    error ForkRpcMissing();

    DeployVault internal script;

    function setUp() public {
        string memory rpc = vm.envOr("MAINNET_RPC_URL", string(""));
        bool missing = bytes(rpc).length == 0;
        if (missing && vm.envOr("FORK_REQUIRED", false)) revert ForkRpcMissing();
        vm.skip(missing, "MAINNET_RPC_URL not set");

        vm.createSelectFork(rpc, FORK_BLOCK);
        script = new DeployVault();
    }

    // shipped 1.toml has no Safe yet: the mainnet deploy is blocked
    function test_loadConfig_revertsWith_SafeNotSet_onFork() public {
        vm.skip(!_shippedSafeIsEmpty(), "1.toml has a Safe");

        vm.expectRevert(DeployVault.SafeNotSet.selector);
        script.loadConfig();
    }

    // runs once 1.toml names the production Safe, the prank covers just the handoff
    function test_run_configuredSafeAcceptsOnFork() public {
        vm.skip(_shippedSafeIsEmpty(), "1.toml has no Safe yet");

        DeployConfig memory cfg = script.loadConfig();
        SampleVault vault = script.run();
        assertEq(vault.pendingOwner(), cfg.safe);

        vm.prank(cfg.safe);
        vault.acceptOwnership();

        assertEq(vault.owner(), cfg.safe);
    }

    // singleton with the placeholder flag cleared still fails
    function test_deploy_revertsWith_NotASafeWallet_realSingleton() public {
        DeployConfig memory cfg = DeployConfig({
            chainId: block.chainid,
            ownerMode: OwnerMode.Safe,
            safe: SAFE_SINGLETON,
            requireSafeCode: true,
            placeholder: false
        });

        vm.expectRevert(abi.encodeWithSelector(DeployVault.NotASafeWallet.selector, SAFE_SINGLETON));
        script.deploy(cfg);
    }

    function _shippedSafeIsEmpty() internal view returns (bool) {
        string memory toml = vm.readFile(string.concat(vm.projectRoot(), "/script/config/1.toml"));
        return !vm.keyExistsToml(toml, ".safe") || bytes(vm.parseTomlString(toml, ".safe")).length == 0;
    }
}
