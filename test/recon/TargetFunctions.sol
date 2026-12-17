// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { BaseTargetFunctions } from "@chimera/BaseTargetFunctions.sol";
import { vm } from "@chimera/Hevm.sol";
import { SampleVault } from "../../src/SampleVault.sol";
import { ISampleVault } from "../../src/interfaces/ISampleVault.sol";
import { Properties } from "./Properties.sol";

// must-succeed calls use t(ok, ...), fuzzers discard plain reverts
abstract contract TargetFunctions is BaseTargetFunctions, Properties {
    uint256 internal constant MAX_DEPOSIT = 100 ether;

    function vault_deposit(uint8 seed, uint96 amt) public {
        address actor = _actor(seed);
        uint256 funds = actor.balance;
        if (funds == 0) return;
        uint256 amount = between(amt, 1, funds < MAX_DEPOSIT ? funds : MAX_DEPOSIT);
        uint256 total = vault.totalDeposits();

        vm.prank(actor);
        (bool ok, bytes memory ret) = address(vault).call{ value: amount }(abi.encodeCall(SampleVault.deposit, ()));

        if (ghostPaused) {
            t(!ok && bytes4(ret) == ISampleVault.DepositsArePaused.selector, "paused deposit did not revert as paused");
            t(vault.totalDeposits() == total, "paused deposit changed the total");
        } else {
            t(ok, "deposit failed");
            ghostBalance[actor] += amount;
            t(vault.totalDeposits() == total + amount, "total differs after the deposit");
        }
    }

    // partial, must succeed paused or not
    function vault_withdraw(uint8 seed, uint96 amt) public {
        address actor = _actor(seed);
        uint256 bal = vault.balanceOf(actor);
        if (bal == 0) return;
        _withdrawAs(actor, between(amt, 1, bal));
    }

    // always withdrawable, paused or not
    function vault_withdrawAll(uint8 seed) public {
        address actor = _actor(seed);
        uint256 bal = vault.balanceOf(actor);
        if (bal == 0) return;
        _withdrawAs(actor, bal);
    }

    function vault_setDepositsPaused_owner(bool paused) public {
        vm.prank(OWNER);
        (bool ok,) = address(vault).call(abi.encodeCall(SampleVault.setDepositsPaused, (paused)));
        t(ok, "owner could not set the pause flag");
        ghostPaused = paused;
        _checkPauseAndOwner();
    }

    function vault_setDepositsPaused_nonOwner(uint8 seed, bool paused) public {
        vm.prank(_actor(seed));
        (bool ok,) = address(vault).call(abi.encodeCall(SampleVault.setDepositsPaused, (paused)));
        t(!ok, "non-owner changed the pause flag");
        _checkPauseAndOwner();
    }

    // no handler accepts, the owner stays OWNER
    function vault_transferOwnership_owner(uint8 seed, bool cancel) public {
        address nominee = cancel ? address(0) : _actor(seed);
        vm.prank(OWNER);
        (bool ok,) = address(vault).call(abi.encodeCall(SampleVault.transferOwnership, (nominee)));
        t(ok, "owner could not nominate a pending owner");
    }

    function vault_acceptOwnership_nonPending(uint8 seed) public {
        address caller = _actor(seed);
        if (caller == vault.pendingOwner()) caller = caller == ACTOR_1 ? ACTOR_2 : ACTOR_1;
        vm.prank(caller);
        (bool ok,) = address(vault).call(abi.encodeCall(SampleVault.acceptOwnership, ()));
        t(!ok, "non-pending actor accepted ownership");
    }

    function vault_transferOwnership_nonOwner(uint8 seed, address newOwner) public {
        vm.prank(_actor(seed));
        (bool ok,) = address(vault).call(abi.encodeCall(SampleVault.transferOwnership, (newOwner)));
        t(!ok, "non-owner started an ownership transfer");
    }

    function _withdrawAs(address actor, uint256 amount) private {
        uint256 before = actor.balance;
        uint256 total = vault.totalDeposits();
        vm.prank(actor);
        (bool ok,) = address(vault).call(abi.encodeCall(SampleVault.withdraw, (amount)));
        t(ok, "withdraw blocked");
        ghostBalance[actor] -= amount;
        t(actor.balance == before + amount, "withdraw paid a different amount");
        t(vault.totalDeposits() == total - amount, "total differs after the withdrawal");
    }

    // read here as well, because Medusa's coverage leaves out the calls of invariants
    function _checkPauseAndOwner() private {
        t(vault.depositsPaused() == ghostPaused, "pause flag differs from the last change");
        t(vault.owner() == OWNER, "owner changed");
    }
}
