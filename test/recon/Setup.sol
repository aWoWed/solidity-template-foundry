// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { BaseSetup } from "@chimera/BaseSetup.sol";
import { vm } from "@chimera/Hevm.sol";
import { SampleVault } from "../../src/SampleVault.sol";

// Echidna and Medusa run this too, so use only the cheatcodes of Chimera's vm
abstract contract Setup is BaseSetup {
    // neither an actor nor a sender of the fuzzers, so no other handler acts as the owner by accident
    address internal constant OWNER = address(0xA11CE);
    // the default senders of Echidna and Medusa
    address internal constant ACTOR_1 = address(0x10000);
    address internal constant ACTOR_2 = address(0x20000);
    address internal constant ACTOR_3 = address(0x30000);
    uint256 internal constant ACTOR_FUNDING = 1000 ether;

    SampleVault internal vault;

    mapping(address actor => uint256 balance) internal ghostBalance;
    bool internal ghostPaused;

    function setup() internal virtual override {
        vm.deal(ACTOR_1, ACTOR_FUNDING);
        vm.deal(ACTOR_2, ACTOR_FUNDING);
        vm.deal(ACTOR_3, ACTOR_FUNDING);

        vault = new SampleVault(OWNER);
        vm.prank(OWNER);
        vault.acceptOwnership();
    }

    // ifs instead of an array, so a proof gets a fixed address on every path
    function _actor(uint8 seed) internal pure returns (address) {
        uint8 i = seed % 3;
        if (i == 0) return ACTOR_1;
        if (i == 1) return ACTOR_2;
        return ACTOR_3;
    }
}
