// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { Test } from "forge-std/Test.sol";
import { FoundryAsserts } from "@chimera/FoundryAsserts.sol";
import { TargetFunctions } from "./TargetFunctions.sol";

// runs the same handlers and invariants in Foundry, for longer with npm run test:deep
contract CryticToFoundry is Test, TargetFunctions, FoundryAsserts {
    function setUp() public {
        setup();

        bytes4[] memory selectors = new bytes4[](8);
        selectors[0] = this.vault_deposit.selector;
        selectors[1] = this.vault_withdraw.selector;
        selectors[2] = this.vault_withdrawAll.selector;
        selectors[3] = this.vault_setDepositsPaused_owner.selector;
        selectors[4] = this.vault_setDepositsPaused_nonOwner.selector;
        selectors[5] = this.vault_transferOwnership_owner.selector;
        selectors[6] = this.vault_transferOwnership_nonOwner.selector;
        selectors[7] = this.vault_acceptOwnership_nonPending.selector;

        targetContract(address(this));
        targetSelector(FuzzSelector({ addr: address(this), selectors: selectors }));
        excludeSender(OWNER);
    }
}
