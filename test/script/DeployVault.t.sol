// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { DeployVault, DeployConfig, OwnerMode } from "../../script/DeployVault.s.sol";
import { SampleVault } from "../../src/SampleVault.sol";
import { MockSafe } from "../mocks/MockSafe.sol";
import { BaseTest } from "../setup/BaseTest.sol";

// placeholder guard needs --broadcast, nightly deploy-guard covers it
// mainnet fork run: test/fork/DeployVault.fork.t.sol
contract DeployVaultTest is BaseTest {
    // Anvil #1, 31337.toml's safe, pending owner in Safe mode
    address internal constant ANVIL_SAFE = 0x70997970C51812dc3A010C7d01b50e0d17dc79C8;

    DeployVault internal script;

    function setUp() public {
        script = new DeployVault();
    }

    // 31337.toml is in deployer mode, the keyless broadcaster is tx.origin
    function test_run_deploysOnLocalChain() public {
        SampleVault vault = script.run();

        assertGt(address(vault).code.length, 0);
        assertEq(vault.owner(), tx.origin);
        assertEq(vault.pendingOwner(), address(0));
        assertFalse(vault.depositsPaused());
        assertEq(vault.totalDeposits(), 0);
    }

    function test_run_safeAcceptsOwnershipLocally() public {
        DeployConfig memory cfg = _localSafeConfig();
        SampleVault vault = script.deploy(cfg);
        assertEq(vault.pendingOwner(), ANVIL_SAFE);
        assertEq(vault.owner(), address(0));

        vm.prank(cfg.safe);
        vault.acceptOwnership();

        assertEq(vault.owner(), cfg.safe);
        assertEq(vault.pendingOwner(), address(0));
    }

    // Sepolia config: deployer mode, placeholder Safe kept
    // Safe mode would hit SafeHasNoCode (next test)
    function test_run_ownerIsDeployerWithPlaceholderSafe() public {
        vm.chainId(11_155_111);
        DeployConfig memory cfg = script.loadConfig();
        assertEq(uint8(cfg.ownerMode), uint8(OwnerMode.Deployer));
        assertTrue(cfg.placeholder);
        assertTrue(cfg.requireSafeCode);
        assertEq(cfg.safe.code.length, 0);

        SampleVault vault = script.run();

        assertEq(vault.owner(), tx.origin);
        assertEq(vault.pendingOwner(), address(0));
    }

    // mainnet config, but its Safe has no code here
    function test_run_revertsWith_SafeHasNoCode() public {
        vm.chainId(1);
        DeployConfig memory cfg = script.loadConfig();

        vm.expectRevert(abi.encodeWithSelector(DeployVault.SafeHasNoCode.selector, cfg.safe));
        script.run();
    }

    // the nightly deploy-guard config has no owner key
    function test_parseConfig_defaultsToSafeWithoutOwnerKey() public {
        DeployConfig memory cfg = script.parseConfig(_localToml(""));
        assertEq(uint8(cfg.ownerMode), uint8(OwnerMode.Safe));

        SampleVault vault = script.deploy(cfg);

        assertEq(vault.pendingOwner(), ANVIL_SAFE);
        assertEq(vault.owner(), address(0));
    }

    function test_parseConfig_revertsWith_UnknownOwnerMode() public {
        vm.expectRevert(abi.encodeWithSelector(DeployVault.UnknownOwnerMode.selector, "multisig"));
        script.parseConfig(_localToml("owner = \"multisig\"\n"));
    }

    function test_deploy_revertsWith_ChainIdMismatch() public {
        DeployConfig memory cfg = _localSafeConfig();
        cfg.chainId = 1;

        vm.expectRevert(abi.encodeWithSelector(DeployVault.ChainIdMismatch.selector, 1, block.chainid));
        script.deploy(cfg);

        cfg.ownerMode = OwnerMode.Deployer;
        vm.expectRevert(abi.encodeWithSelector(DeployVault.ChainIdMismatch.selector, 1, block.chainid));
        script.deploy(cfg);
    }

    // chain_id matches, mainnet still needs a Safe
    function test_deploy_revertsWith_DeployerModeOnMainnet() public {
        vm.chainId(1);
        DeployConfig memory cfg = script.loadConfig();
        cfg.ownerMode = OwnerMode.Deployer;
        assertEq(cfg.chainId, 1);

        vm.expectRevert(DeployVault.DeployerModeOnMainnet.selector);
        script.deploy(cfg);
    }

    function test_deploy_revertsWith_SafeIsZeroAddress() public {
        DeployConfig memory cfg = _localSafeConfig();
        cfg.safe = address(0);

        vm.expectRevert(DeployVault.SafeIsZeroAddress.selector);
        script.deploy(cfg);
    }

    // singleton shape (threshold 1, no owners), placeholder flag cleared
    function test_deploy_revertsWith_NotASafeWallet() public {
        MockSafe singletonLike = new MockSafe(1, new address[](0));

        vm.expectRevert(abi.encodeWithSelector(DeployVault.NotASafeWallet.selector, address(singletonLike)));
        script.deploy(_safeConfig(address(singletonLike)));

        address[] memory owners = new address[](1);
        owners[0] = alice;
        MockSafe noThreshold = new MockSafe(0, owners);

        vm.expectRevert(abi.encodeWithSelector(DeployVault.NotASafeWallet.selector, address(noThreshold)));
        script.deploy(_safeConfig(address(noThreshold)));

        address notASafe = address(new SampleVault(ANVIL_SAFE));

        vm.expectRevert(abi.encodeWithSelector(DeployVault.NotASafeWallet.selector, notASafe));
        script.deploy(_safeConfig(notASafe));
    }

    function test_deploy_acceptsSafeShapedOwner() public {
        address[] memory owners = new address[](2);
        owners[0] = alice;
        owners[1] = bob;
        MockSafe safe = new MockSafe(1, owners);

        SampleVault vault = script.deploy(_safeConfig(address(safe)));

        assertEq(vault.pendingOwner(), address(safe));
        assertEq(vault.owner(), address(0));
    }

    // no key and no --sender: the broadcaster is tx.origin
    function test_deploy_revertsWith_DeployerIsSafe() public {
        DeployConfig memory cfg = _localSafeConfig();
        cfg.safe = tx.origin;

        vm.expectRevert(abi.encodeWithSelector(DeployVault.DeployerIsSafe.selector, tx.origin));
        script.deploy(cfg);
    }

    // next CREATE address mocked to report another pendingOwner
    // etch: mockCall's leftover code would block the CREATE
    function test_deploy_revertsWith_PostDeployCheckFailed() public {
        DeployConfig memory cfg = _localSafeConfig();
        address next = vm.computeCreateAddress(tx.origin, vm.getNonce(tx.origin));
        vm.mockCall(next, abi.encodeCall(SampleVault.pendingOwner, ()), abi.encode(carol));
        vm.etch(next, "");

        vm.expectRevert(DeployVault.PostDeployCheckFailed.selector);
        script.deploy(cfg);
    }

    // as above, mocked owner() after the deployer accepts
    function test_deploy_revertsWith_PostDeployCheckFailed_deployerMode() public {
        DeployConfig memory cfg = script.loadConfig();
        cfg.ownerMode = OwnerMode.Deployer;
        address next = vm.computeCreateAddress(tx.origin, vm.getNonce(tx.origin));
        vm.mockCall(next, abi.encodeCall(SampleVault.owner, ()), abi.encode(carol));
        vm.etch(next, "");

        vm.expectRevert(DeployVault.PostDeployCheckFailed.selector);
        script.deploy(cfg);
    }

    // script/config/31337.toml in Safe mode, Anvil #1 needs no code
    function _localSafeConfig() internal view returns (DeployConfig memory cfg) {
        cfg = script.loadConfig();
        cfg.ownerMode = OwnerMode.Safe;
    }

    // 31337.toml as text, ownerLine replacing its owner line
    function _localToml(string memory ownerLine) internal pure returns (string memory) {
        return string.concat(
            "chain_id = 31337\n",
            ownerLine,
            "safe = \"",
            vm.toString(ANVIL_SAFE),
            "\"\nrequire_safe_code = false\nplaceholder = false\n"
        );
    }

    function _safeConfig(address safe) internal view returns (DeployConfig memory) {
        return DeployConfig({
            chainId: block.chainid, ownerMode: OwnerMode.Safe, safe: safe, requireSafeCode: true, placeholder: false
        });
    }
}
