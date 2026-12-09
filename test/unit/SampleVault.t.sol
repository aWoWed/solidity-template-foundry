// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { Test } from "forge-std/Test.sol";
import { SampleVault } from "../../src/SampleVault.sol";
import { ReentrantAttacker } from "../mocks/ReentrantAttacker.sol";
import { RejectingReceiver } from "../mocks/RejectingReceiver.sol";
import { ViewProbeReceiver } from "../mocks/ViewProbeReceiver.sol";

contract SampleVaultTest is Test {
    address internal constant SAFE = address(0x5AFE);
    uint256 internal constant FUNDING = 100 ether;

    SampleVault internal vault;
    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");

    function setUp() public {
        vault = new SampleVault(SAFE);
        vm.deal(alice, FUNDING);
        vm.deal(bob, FUNDING);
    }

    function test_Constructor_NominatesPendingOwnerOnly() public view {
        assertEq(vault.pendingOwner(), SAFE);
        assertEq(vault.owner(), address(0));
        assertFalse(vault.depositsPaused());
        assertEq(vault.totalDeposits(), 0);
    }

    function test_Constructor_EmitsOwnershipTransferStarted() public {
        address predicted = vm.computeCreateAddress(address(this), vm.getNonce(address(this)));
        vm.expectEmit(predicted);
        emit SampleVault.OwnershipTransferStarted(address(0), SAFE);
        new SampleVault(SAFE);
    }

    function test_RevertWhen_ConstructorGetsZeroAddress() public {
        vm.expectRevert(SampleVault.ZeroAddress.selector);
        new SampleVault(address(0));
    }

    function test_Deposit_CreditsAndEmits() public {
        vm.expectEmit(address(vault));
        emit SampleVault.Deposited(alice, 1 ether);
        _deposit(alice, 1 ether);

        assertEq(vault.balanceOf(alice), 1 ether);
        assertEq(vault.totalDeposits(), 1 ether);
        assertEq(address(vault).balance, 1 ether);
        assertEq(alice.balance, FUNDING - 1 ether);
    }

    function test_RevertWhen_DepositIsZero() public {
        vm.expectRevert(SampleVault.ZeroAmount.selector);
        _deposit(alice, 0);
    }

    function test_RevertWhen_DepositWhilePaused() public {
        _acceptAndPause();

        vm.expectRevert(SampleVault.DepositsArePaused.selector);
        _deposit(alice, 1 ether);
    }

    function test_Withdraw_DebitsPaysAndEmits() public {
        _deposit(alice, 3 ether);

        vm.expectEmit(address(vault));
        emit SampleVault.Withdrawn(alice, 1 ether);
        vm.prank(alice);
        vault.withdraw(1 ether);

        assertEq(vault.balanceOf(alice), 2 ether);
        assertEq(vault.totalDeposits(), 2 ether);
        assertEq(address(vault).balance, 2 ether);
        assertEq(alice.balance, FUNDING - 2 ether);
    }

    function test_RevertWhen_WithdrawIsZero() public {
        _deposit(alice, 1 ether);

        vm.expectRevert(SampleVault.ZeroAmount.selector);
        vm.prank(alice);
        vault.withdraw(0);
    }

    function test_RevertWhen_WithdrawExceedsBalance() public {
        _deposit(alice, 1 ether);

        vm.expectRevert(abi.encodeWithSelector(SampleVault.InsufficientBalance.selector, 2 ether, 1 ether));
        vm.prank(alice);
        vault.withdraw(2 ether);
    }

    function test_RevertWhen_WithdrawToAccountThatRejectsEth() public {
        RejectingReceiver receiver = new RejectingReceiver(vault);
        receiver.deposit{ value: 1 ether }();

        vm.expectRevert(SampleVault.EthTransferFailed.selector);
        receiver.withdraw(1 ether);

        assertEq(vault.balanceOf(address(receiver)), 1 ether);
        assertEq(vault.totalDeposits(), 1 ether);
    }

    function test_Withdraw_SucceedsWhileDepositsPaused() public {
        _deposit(alice, 2 ether);
        _acceptAndPause();

        vm.prank(alice);
        vault.withdraw(2 ether);

        assertTrue(vault.depositsPaused());
        assertEq(vault.balanceOf(alice), 0);
        assertEq(vault.totalDeposits(), 0);
        assertEq(alice.balance, FUNDING);
    }

    function test_Reentrancy_OverWithdrawFails() public {
        ReentrantAttacker attacker = new ReentrantAttacker(vault);
        attacker.deposit{ value: 1 ether }();
        _deposit(alice, 5 ether);

        attacker.attack(1 ether, 1 ether);

        assertTrue(attacker.reentered());
        assertFalse(attacker.reentryOk());
        assertEq(
            attacker.reentryRevertData(), abi.encodeWithSelector(SampleVault.InsufficientBalance.selector, 1 ether, 0)
        );
        assertEq(address(attacker).balance, 1 ether);
        assertEq(vault.balanceOf(address(attacker)), 0);
        assertEq(vault.totalDeposits(), 5 ether);
        assertEq(address(vault).balance, 5 ether);
    }

    function testFuzz_Reentrancy_NeverExtractsMoreThanDeposited(
        uint96 depositAmount,
        uint96 firstAmount,
        uint96 reentryAmount
    ) public {
        uint256 deposited = bound(depositAmount, 1, FUNDING);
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

    function test_ViewsConsistentDuringWithdrawCallback() public {
        ViewProbeReceiver probe = new ViewProbeReceiver(vault);
        _deposit(alice, 3 ether);
        probe.deposit{ value: 2 ether }();

        probe.withdraw(1 ether);

        assertTrue(probe.probed());
        assertEq(probe.seenVaultBalance(), probe.seenTotalDeposits());
        assertEq(probe.seenTotalDeposits(), 4 ether);
    }

    function test_RevertWhen_NonOwnerTransfersOwnership() public {
        _accept();

        vm.expectRevert(abi.encodeWithSelector(SampleVault.Unauthorized.selector, alice));
        vm.prank(alice);
        vault.transferOwnership(alice);
    }

    function test_RevertWhen_PendingOwnerTransfersBeforeAccepting() public {
        vm.expectRevert(abi.encodeWithSelector(SampleVault.Unauthorized.selector, SAFE));
        vm.prank(SAFE);
        vault.transferOwnership(bob);
    }

    function test_TransferOwnership_SetsPendingAndEmits() public {
        _accept();

        vm.expectEmit(address(vault));
        emit SampleVault.OwnershipTransferStarted(SAFE, bob);
        vm.prank(SAFE);
        vault.transferOwnership(bob);

        assertEq(vault.pendingOwner(), bob);
        assertEq(vault.owner(), SAFE);
    }

    function test_TransferOwnership_ZeroCancelsPending() public {
        _accept();
        vm.prank(SAFE);
        vault.transferOwnership(bob);

        vm.expectEmit(address(vault));
        emit SampleVault.OwnershipTransferStarted(SAFE, address(0));
        vm.prank(SAFE);
        vault.transferOwnership(address(0));

        assertEq(vault.pendingOwner(), address(0));
        vm.expectRevert(abi.encodeWithSelector(SampleVault.Unauthorized.selector, bob));
        vm.prank(bob);
        vault.acceptOwnership();
    }

    // callers either side of SAFE catch `<` or `>` in place of `!=`
    function test_RevertWhen_NonPendingAcceptsOwnership() public {
        address below = address(uint160(SAFE) - 1);
        address above = address(uint160(SAFE) + 1);

        vm.expectRevert(abi.encodeWithSelector(SampleVault.Unauthorized.selector, below));
        vm.prank(below);
        vault.acceptOwnership();

        vm.expectRevert(abi.encodeWithSelector(SampleVault.Unauthorized.selector, above));
        vm.prank(above);
        vault.acceptOwnership();
    }

    function test_AcceptOwnership_SetsOwnerClearsPendingAndEmits() public {
        vm.expectEmit(address(vault));
        emit SampleVault.OwnershipTransferred(address(0), SAFE);
        vm.prank(SAFE);
        vault.acceptOwnership();

        assertEq(vault.owner(), SAFE);
        assertEq(vault.pendingOwner(), address(0));
    }

    function test_AcceptOwnership_HandsOverFromCurrentOwner() public {
        _accept();
        vm.prank(SAFE);
        vault.transferOwnership(bob);

        vm.expectEmit(address(vault));
        emit SampleVault.OwnershipTransferred(SAFE, bob);
        vm.prank(bob);
        vault.acceptOwnership();

        assertEq(vault.owner(), bob);
        vm.expectRevert(abi.encodeWithSelector(SampleVault.Unauthorized.selector, SAFE));
        vm.prank(SAFE);
        vault.setDepositsPaused(true);
    }

    // owner() is address(0) until acceptance, nobody signs as it
    function testFuzz_RevertWhen_PauseBeforeAcceptance(address caller, bool paused) public {
        vm.assume(caller != address(0));

        vm.expectRevert(abi.encodeWithSelector(SampleVault.Unauthorized.selector, caller));
        vm.prank(caller);
        vault.setDepositsPaused(paused);
    }

    function test_RevertWhen_PendingOwnerPausesBeforeAccepting() public {
        vm.expectRevert(abi.encodeWithSelector(SampleVault.Unauthorized.selector, SAFE));
        vm.prank(SAFE);
        vault.setDepositsPaused(true);
    }

    function test_RevertWhen_NonOwnerPauses() public {
        _accept();

        vm.expectRevert(abi.encodeWithSelector(SampleVault.Unauthorized.selector, alice));
        vm.prank(alice);
        vault.setDepositsPaused(true);
    }

    function test_SetDepositsPaused_TogglesAndEmits() public {
        _accept();

        vm.expectEmit(address(vault));
        emit SampleVault.DepositsPausedSet(true);
        vm.prank(SAFE);
        vault.setDepositsPaused(true);
        assertTrue(vault.depositsPaused());

        vm.expectEmit(address(vault));
        emit SampleVault.DepositsPausedSet(false);
        vm.prank(SAFE);
        vault.setDepositsPaused(false);
        assertFalse(vault.depositsPaused());

        _deposit(alice, 1 ether);
        assertEq(vault.balanceOf(alice), 1 ether);
    }

    function test_RevertWhen_EthSentDirectly() public {
        vm.prank(alice);
        (bool ok,) = address(vault).call{ value: 1 ether }("");
        assertFalse(ok, "plain transfer accepted");

        vm.prank(alice);
        (ok,) = address(vault).call{ value: 1 ether }(hex"deadbeef");
        assertFalse(ok, "unknown selector accepted");

        assertEq(address(vault).balance, 0);
    }

    function testFuzz_DepositWithdraw(uint96 depositAmount, uint96 withdrawAmount) public {
        uint256 deposited = bound(depositAmount, 1, FUNDING);
        uint256 withdrawn = bound(withdrawAmount, 1, deposited);

        _deposit(alice, deposited);
        vm.prank(alice);
        vault.withdraw(withdrawn);

        assertEq(vault.balanceOf(alice), deposited - withdrawn);
        assertEq(vault.totalDeposits(), deposited - withdrawn);
        assertEq(address(vault).balance, deposited - withdrawn);
        assertEq(alice.balance, FUNDING - deposited + withdrawn);
    }

    function testFuzz_WithdrawBeyondBalanceReverts(uint96 depositAmount, uint256 withdrawAmount) public {
        uint256 deposited = bound(depositAmount, 1, FUNDING);
        uint256 requested = bound(withdrawAmount, deposited + 1, type(uint256).max);

        _deposit(alice, deposited);
        vm.expectRevert(abi.encodeWithSelector(SampleVault.InsufficientBalance.selector, requested, deposited));
        vm.prank(alice);
        vault.withdraw(requested);
    }

    // ------------------------------------------------------------------ helpers

    function _deposit(address account, uint256 amount) internal {
        vm.prank(account);
        vault.deposit{ value: amount }();
    }

    function _accept() internal {
        vm.prank(SAFE);
        vault.acceptOwnership();
    }

    function _acceptAndPause() internal {
        _accept();
        vm.prank(SAFE);
        vault.setDepositsPaused(true);
    }
}
