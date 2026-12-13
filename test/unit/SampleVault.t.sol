// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { SampleVault } from "../../src/SampleVault.sol";
import { ISampleVault } from "../../src/interfaces/ISampleVault.sol";
import { VaultFixture } from "../setup/VaultFixture.sol";
import { ReentrantAttacker } from "../mocks/ReentrantAttacker.sol";
import { RejectingReceiver } from "../mocks/RejectingReceiver.sol";
import { ViewProbeReceiver } from "../mocks/ViewProbeReceiver.sol";

contract SampleVaultTest is VaultFixture {
    function test_constructor_nominatesPendingOwnerAndEmits() public {
        address predicted = vm.computeCreateAddress(address(this), vm.getNonce(address(this)));
        vm.expectEmit(predicted);
        emit ISampleVault.OwnershipTransferStarted(address(0), SAFE);
        SampleVault fresh = new SampleVault(SAFE);

        assertEq(fresh.pendingOwner(), SAFE);
        assertEq(fresh.owner(), address(0));
        assertFalse(fresh.depositsPaused());
        assertEq(fresh.totalDeposits(), 0);
    }

    function test_constructor_revertsWith_ZeroAddress() public {
        vm.expectRevert(ISampleVault.ZeroAddress.selector);
        new SampleVault(address(0));
    }

    function test_deposit_creditsAndEmits() public {
        vm.expectEmit(address(vault));
        emit ISampleVault.Deposited(alice, 1 ether);
        _deposit(alice, 1 ether);

        assertEq(vault.balanceOf(alice), 1 ether);
        assertEq(vault.totalDeposits(), 1 ether);
        assertEq(address(vault).balance, 1 ether);
        assertEq(alice.balance, ACTOR_FUNDING - 1 ether);
    }

    function test_deposit_revertsWith_ZeroAmount() public {
        vm.expectRevert(ISampleVault.ZeroAmount.selector);
        _deposit(alice, 0);
    }

    function test_deposit_revertsWith_DepositsArePaused() public {
        _acceptOwnershipAndPause();

        vm.expectRevert(ISampleVault.DepositsArePaused.selector);
        _deposit(alice, 1 ether);
    }

    function test_withdraw_debitsPaysAndEmits() public {
        _deposit(alice, 3 ether);

        vm.expectEmit(address(vault));
        emit ISampleVault.Withdrawn(alice, 1 ether);
        vm.prank(alice);
        vault.withdraw(1 ether);

        assertEq(vault.balanceOf(alice), 2 ether);
        assertEq(vault.totalDeposits(), 2 ether);
        assertEq(address(vault).balance, 2 ether);
        assertEq(alice.balance, ACTOR_FUNDING - 2 ether);
    }

    function test_withdraw_revertsWith_ZeroAmount() public {
        _deposit(alice, 1 ether);

        vm.expectRevert(ISampleVault.ZeroAmount.selector);
        vm.prank(alice);
        vault.withdraw(0);
    }

    function test_withdraw_revertsWith_InsufficientBalance() public {
        _deposit(alice, 1 ether);

        vm.expectRevert(abi.encodeWithSelector(ISampleVault.InsufficientBalance.selector, 2 ether, 1 ether));
        vm.prank(alice);
        vault.withdraw(2 ether);
    }

    function test_withdraw_revertsWith_EthTransferFailed() public {
        RejectingReceiver receiver = new RejectingReceiver(vault);
        receiver.deposit{ value: 1 ether }();

        vm.expectRevert(ISampleVault.EthTransferFailed.selector);
        receiver.withdraw(1 ether);

        assertEq(vault.balanceOf(address(receiver)), 1 ether);
        assertEq(vault.totalDeposits(), 1 ether);
    }

    function test_withdraw_succeedsWhileDepositsPaused() public {
        _deposit(alice, 2 ether);
        _acceptOwnershipAndPause();

        vm.prank(alice);
        vault.withdraw(2 ether);

        assertTrue(vault.depositsPaused());
        assertEq(vault.balanceOf(alice), 0);
        assertEq(vault.totalDeposits(), 0);
        assertEq(alice.balance, ACTOR_FUNDING);
    }

    function test_withdraw_reentrantOverWithdrawFails() public {
        ReentrantAttacker attacker = new ReentrantAttacker(vault);
        attacker.deposit{ value: 1 ether }();
        _deposit(alice, 5 ether);

        attacker.attack(1 ether, 1 ether);

        assertTrue(attacker.reentered());
        assertFalse(attacker.reentryOk());
        assertEq(
            attacker.reentryRevertData(), abi.encodeWithSelector(ISampleVault.InsufficientBalance.selector, 1 ether, 0)
        );
        assertEq(address(attacker).balance, 1 ether);
        assertEq(vault.balanceOf(address(attacker)), 0);
        assertEq(vault.totalDeposits(), 5 ether);
        assertEq(address(vault).balance, 5 ether);
    }

    function testFuzz_withdraw_reentrancyNeverExtractsMoreThanDeposited(
        uint96 depositAmount,
        uint96 firstAmount,
        uint96 reentryAmount
    ) public {
        uint256 deposited = bound(depositAmount, 1, ACTOR_FUNDING);
        uint256 first = bound(firstAmount, 1, deposited);
        uint256 second = bound(reentryAmount, 1, deposited);
        ReentrantAttacker attacker = new ReentrantAttacker(vault);
        attacker.deposit{ value: deposited }();
        _deposit(alice, 5 ether);

        attacker.attack(first, second);

        uint256 extracted = address(attacker).balance;
        assertEq(attacker.reentryOk(), second <= deposited - first);
        assertEq(extracted, attacker.reentryOk() ? first + second : first);
        assertLe(extracted, deposited);
        assertEq(vault.balanceOf(address(attacker)), deposited - extracted);
        assertEq(vault.totalDeposits(), 5 ether + deposited - extracted);
        assertEq(address(vault).balance, vault.totalDeposits());
    }

    function test_withdraw_viewsConsistentDuringCallback() public {
        ViewProbeReceiver probe = new ViewProbeReceiver(vault);
        _deposit(alice, 3 ether);
        probe.deposit{ value: 2 ether }();

        probe.withdraw(1 ether);

        assertTrue(probe.probed());
        assertEq(probe.seenVaultBalance(), probe.seenTotalDeposits());
        assertEq(probe.seenTotalDeposits(), 4 ether);
    }

    function test_transferOwnership_revertsWith_Unauthorized_nonOwner() public {
        _acceptOwnership();

        vm.expectRevert(abi.encodeWithSelector(ISampleVault.Unauthorized.selector, alice));
        vm.prank(alice);
        vault.transferOwnership(alice);
    }

    function test_transferOwnership_revertsWith_Unauthorized_pendingOwner() public {
        vm.expectRevert(abi.encodeWithSelector(ISampleVault.Unauthorized.selector, SAFE));
        vm.prank(SAFE);
        vault.transferOwnership(bob);
    }

    function test_transferOwnership_setsPendingAndEmits() public {
        _acceptOwnership();

        vm.recordLogs();
        vm.expectEmit(address(vault));
        emit ISampleVault.OwnershipTransferStarted(SAFE, bob);
        vm.prank(SAFE);
        vault.transferOwnership(bob);
        _assertEventNotEmitted(address(vault), ISampleVault.OwnershipTransferred.selector);

        assertEq(vault.pendingOwner(), bob);
        assertEq(vault.owner(), SAFE);
    }

    function test_transferOwnership_zeroCancelsPending() public {
        _acceptOwnership();
        vm.prank(SAFE);
        vault.transferOwnership(bob);

        vm.expectEmit(address(vault));
        emit ISampleVault.OwnershipTransferStarted(SAFE, address(0));
        vm.prank(SAFE);
        vault.transferOwnership(address(0));

        assertEq(vault.pendingOwner(), address(0));
        vm.expectRevert(abi.encodeWithSelector(ISampleVault.Unauthorized.selector, bob));
        vm.prank(bob);
        vault.acceptOwnership();
    }

    // callers either side of SAFE catch `<` or `>` in place of `!=`
    function test_acceptOwnership_revertsWith_Unauthorized_nonPending() public {
        address below = address(uint160(SAFE) - 1);
        address above = address(uint160(SAFE) + 1);

        vm.expectRevert(abi.encodeWithSelector(ISampleVault.Unauthorized.selector, below));
        vm.prank(below);
        vault.acceptOwnership();

        vm.expectRevert(abi.encodeWithSelector(ISampleVault.Unauthorized.selector, above));
        vm.prank(above);
        vault.acceptOwnership();
    }

    function test_acceptOwnership_setsOwnerClearsPendingAndEmits() public {
        vm.expectEmit(address(vault));
        emit ISampleVault.OwnershipTransferred(address(0), SAFE);
        vm.prank(SAFE);
        vault.acceptOwnership();

        assertEq(vault.owner(), SAFE);
        assertEq(vault.pendingOwner(), address(0));
    }

    function test_acceptOwnership_handsOverFromCurrentOwner() public {
        _acceptOwnership();
        vm.prank(SAFE);
        vault.transferOwnership(bob);

        vm.expectEmit(address(vault));
        emit ISampleVault.OwnershipTransferred(SAFE, bob);
        vm.prank(bob);
        vault.acceptOwnership();

        assertEq(vault.owner(), bob);
        vm.expectRevert(abi.encodeWithSelector(ISampleVault.Unauthorized.selector, SAFE));
        vm.prank(SAFE);
        vault.setDepositsPaused(true);
    }

    // owner() is address(0) until acceptance, nobody signs as it
    function testFuzz_setDepositsPaused_revertsWith_Unauthorized_beforeAcceptance(address caller, bool paused) public {
        vm.assume(caller != address(0));

        vm.expectRevert(abi.encodeWithSelector(ISampleVault.Unauthorized.selector, SAFE));
        vm.prank(SAFE);
        vault.setDepositsPaused(true);

        vm.expectRevert(abi.encodeWithSelector(ISampleVault.Unauthorized.selector, caller));
        vm.prank(caller);
        vault.setDepositsPaused(paused);
    }

    function test_setDepositsPaused_revertsWith_Unauthorized_nonOwner() public {
        _acceptOwnership();

        vm.expectRevert(abi.encodeWithSelector(ISampleVault.Unauthorized.selector, alice));
        vm.prank(alice);
        vault.setDepositsPaused(true);
    }

    function test_setDepositsPaused_togglesAndEmits() public {
        _acceptOwnership();

        vm.expectEmit(address(vault));
        emit ISampleVault.DepositsPausedSet(true);
        vm.prank(SAFE);
        vault.setDepositsPaused(true);
        assertTrue(vault.depositsPaused());

        vm.expectEmit(address(vault));
        emit ISampleVault.DepositsPausedSet(false);
        vm.prank(SAFE);
        vault.setDepositsPaused(false);
        assertFalse(vault.depositsPaused());

        _deposit(alice, 1 ether);
        assertEq(vault.balanceOf(alice), 1 ether);
    }

    function test_fallback_rejectsEth() public {
        vm.prank(alice);
        (bool ok,) = address(vault).call{ value: 1 ether }("");
        assertFalse(ok, "plain transfer accepted");

        vm.prank(alice);
        (ok,) = address(vault).call{ value: 1 ether }(hex"deadbeef");
        assertFalse(ok, "unknown selector accepted");

        assertEq(address(vault).balance, 0);
    }

    function testFuzz_withdraw_afterDeposit(uint96 depositAmount, uint96 withdrawAmount) public {
        uint256 deposited = bound(depositAmount, 1, ACTOR_FUNDING);
        uint256 withdrawn = bound(withdrawAmount, 1, deposited);

        _deposit(alice, deposited);
        vm.prank(alice);
        vault.withdraw(withdrawn);

        assertEq(vault.balanceOf(alice), deposited - withdrawn);
        assertEq(vault.totalDeposits(), deposited - withdrawn);
        assertEq(address(vault).balance, deposited - withdrawn);
        assertEq(alice.balance, ACTOR_FUNDING - deposited + withdrawn);
    }

    function testFuzz_withdraw_revertsWith_InsufficientBalance(uint96 depositAmount, uint256 withdrawAmount) public {
        uint256 deposited = bound(depositAmount, 1, ACTOR_FUNDING);
        uint256 requested = bound(withdrawAmount, deposited + 1, type(uint256).max);

        _deposit(alice, deposited);
        vm.expectRevert(abi.encodeWithSelector(ISampleVault.InsufficientBalance.selector, requested, deposited));
        vm.prank(alice);
        vault.withdraw(requested);
    }
}
