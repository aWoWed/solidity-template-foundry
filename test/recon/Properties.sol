// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { Asserts } from "@chimera/Asserts.sol";
import { Setup } from "./Setup.sol";

// Foundry and Medusa check these after every handler call
// Echidna's assertion mode calls them as targets
abstract contract Properties is Setup, Asserts {
    // exact here: nothing in this harness force-sends ETH
    // production needs `>=` (selfdestruct, validator withdrawals)
    function invariant_accounting() public returns (bool) {
        uint256 total = vault.totalDeposits();
        uint256 sum = vault.balanceOf(ACTOR_1) + vault.balanceOf(ACTOR_2) + vault.balanceOf(ACTOR_3);
        t(sum == total, "sum of balances != totalDeposits");
        t(address(vault).balance == total, "ETH balance != totalDeposits");
        return true;
    }

    function invariant_ghostBalances() public returns (bool) {
        t(vault.balanceOf(ACTOR_1) == ghostBalance[ACTOR_1], "ACTOR_1 balance != ghost");
        t(vault.balanceOf(ACTOR_2) == ghostBalance[ACTOR_2], "ACTOR_2 balance != ghost");
        t(vault.balanceOf(ACTOR_3) == ghostBalance[ACTOR_3], "ACTOR_3 balance != ghost");
        return true;
    }

    // only vault_setDepositsPaused_owner updates ghostPaused
    function invariant_onlyOwnerPauses() public returns (bool) {
        t(vault.depositsPaused() == ghostPaused, "pause flag changed outside the owner handler");
        t(vault.owner() == OWNER, "owner changed");
        return true;
    }

    function invariant_solvency() public returns (bool) {
        t(address(vault).balance >= vault.totalDeposits(), "ETH balance < totalDeposits");
        return true;
    }
}
