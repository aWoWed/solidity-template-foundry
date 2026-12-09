// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { Test } from "forge-std/Test.sol";
import { FoundryAsserts } from "@chimera/FoundryAsserts.sol";
import { Proofs } from "./Proofs.sol";

// concrete runs of every proof catch reverts and over-strict preconditions before Echidna
contract ProofsToFoundry is Test, Proofs, FoundryAsserts {
    function setUp() public {
        setup();
    }

    function testFuzz_prove_accounting(uint96 a, uint96 b, uint96 w, bool paused, uint8 i) public {
        prove_accounting(a, b, w, paused, i);
    }

    function testFuzz_prove_withdrawAlwaysPossible(uint96 a, bool paused, uint8 i) public {
        prove_withdrawAlwaysPossible(a, paused, i);
    }

    function testFuzz_prove_onlyOwnerCanPause(uint8 i, bool p) public {
        prove_onlyOwnerCanPause(i, p);
    }
}
