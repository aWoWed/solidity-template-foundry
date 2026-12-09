// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { Asserts } from "@chimera/Asserts.sol";
import { vm } from "@chimera/Hevm.sol";
import { SampleVault } from "../../src/SampleVault.sol";
import { Setup } from "./Setup.sol";

// single-tx proofs from the post-setup state, checked symbolically
// every prove_X has a check_reach_X canary
// an unfalsified canary means a vacuous proof
// uint96 amounts, exact funding, no loops
abstract contract Proofs is Setup, Asserts {
    function prove_accounting(uint96 a, uint96 b, uint96 w, bool paused, uint8 i) public {
        _accounting(a, b, w, paused, i);
    }

    function check_reach_accounting(uint96 a, uint96 b, uint96 w, bool paused, uint8 i) public {
        _accounting(a, b, w, paused, i);
        t(false, "reach");
    }

    function prove_withdrawAlwaysPossible(uint96 a, bool paused, uint8 i) public {
        _withdrawAlwaysPossible(a, paused, i);
    }

    function check_reach_withdrawAlwaysPossible(uint96 a, bool paused, uint8 i) public {
        _withdrawAlwaysPossible(a, paused, i);
        t(false, "reach");
    }

    function prove_onlyOwnerCanPause(uint8 i, bool p) public {
        _onlyOwnerCanPause(i, p);
    }

    function check_reach_onlyOwnerCanPause(uint8 i, bool p) public {
        _onlyOwnerCanPause(i, p);
        t(false, "reach");
    }

    function _accounting(uint96 a, uint96 b, uint96 w, bool paused, uint8 i) private {
        precondition(a > 0 && b > 0 && w > 0 && w <= a);
        address user = _actor(i);
        address other = user == ACTOR_1 ? ACTOR_2 : ACTOR_1;

        _deposit(user, a);
        _deposit(other, b);
        if (paused) _pause();
        _withdraw(user, w);

        uint256 total = vault.totalDeposits();
        t(vault.balanceOf(user) == uint256(a) - w, "user balance");
        t(vault.balanceOf(other) == b, "other balance");
        t(total == uint256(a) - w + b, "totalDeposits");
        t(address(vault).balance == total, "ETH balance != totalDeposits");
    }

    function _withdrawAlwaysPossible(uint96 a, bool paused, uint8 i) private {
        precondition(a > 0);
        address user = _actor(i);

        _deposit(user, a);
        if (paused) _pause();
        _withdraw(user, a);

        t(vault.balanceOf(user) == 0, "balance left after full withdrawal");
    }

    function _onlyOwnerCanPause(uint8 i, bool p) private {
        address caller = _actor(i);
        bool before = vault.depositsPaused();

        vm.prank(caller);
        (bool ok,) = address(vault).call(abi.encodeCall(SampleVault.setDepositsPaused, (p)));

        t(!ok, "non-owner changed the pause flag");
        t(vault.depositsPaused() == before, "pause flag changed");
        t(vault.owner() == OWNER, "owner changed");
    }

    function _deposit(address user, uint96 amount) private {
        vm.deal(user, amount);
        vm.prank(user);
        (bool ok,) = address(vault).call{ value: amount }(abi.encodeCall(SampleVault.deposit, ()));
        t(ok, "deposit failed");
    }

    function _pause() private {
        vm.prank(OWNER);
        (bool ok,) = address(vault).call(abi.encodeCall(SampleVault.setDepositsPaused, (true)));
        t(ok, "owner could not pause");
    }

    function _withdraw(address user, uint256 amount) private {
        uint256 before = user.balance;
        vm.prank(user);
        (bool ok,) = address(vault).call(abi.encodeCall(SampleVault.withdraw, (amount)));
        t(ok, "withdraw blocked");
        t(user.balance == before + amount, "withdraw paid a different amount");
    }
}
