// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { VaultFixture } from "../setup/VaultFixture.sol";

// gas per state-changing call, kept in snapshots/SampleVault.json
// npm run check fails on any diff, gas:snapshot rewrites it
// snapshot straight after the call, assert after
contract SampleVaultGasTest is VaultFixture {
    string private constant GROUP = "SampleVault";

    function test_deposit_first() public {
        _deposit(alice, 1 ether);
        vm.snapshotGasLastFrame(GROUP, "deposit: first");
        assertEq(vault.balanceOf(alice), 1 ether);
    }

    function test_deposit_repeat() public {
        _deposit(alice, 1 ether);
        _deposit(alice, 1 ether);
        vm.snapshotGasLastFrame(GROUP, "deposit: repeat");
        assertEq(vault.balanceOf(alice), 2 ether);
    }

    function test_withdraw_partial() public {
        _deposit(alice, 2 ether);
        vm.prank(alice);
        vault.withdraw(1 ether);
        vm.snapshotGasLastFrame(GROUP, "withdraw: partial");
        assertEq(vault.balanceOf(alice), 1 ether);
    }

    function test_withdraw_full() public {
        _deposit(alice, 1 ether);
        vm.prank(alice);
        vault.withdraw(1 ether);
        vm.snapshotGasLastFrame(GROUP, "withdraw: full");
        assertEq(vault.balanceOf(alice), 0);
    }

    function test_setDepositsPaused_pauses() public {
        _acceptOwnership();
        vm.prank(SAFE);
        vault.setDepositsPaused(true);
        vm.snapshotGasLastFrame(GROUP, "setDepositsPaused");
        assertTrue(vault.depositsPaused());
    }

    function test_transferOwnership_nominatesSuccessor() public {
        _acceptOwnership();
        vm.prank(SAFE);
        vault.transferOwnership(alice);
        vm.snapshotGasLastFrame(GROUP, "transferOwnership");
        assertEq(vault.pendingOwner(), alice);
    }

    function test_acceptOwnership_setsOwner() public {
        _acceptOwnership();
        vm.snapshotGasLastFrame(GROUP, "acceptOwnership");
        assertEq(vault.owner(), SAFE);
    }
}
