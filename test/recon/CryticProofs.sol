// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { CryticAsserts } from "@chimera/CryticAsserts.sol";
import { Proofs } from "./Proofs.sol";

// entry point for echidna:verify, never seen by the fuzzers
contract CryticProofs is Proofs, CryticAsserts {
    constructor() payable {
        setup();
    }
}
