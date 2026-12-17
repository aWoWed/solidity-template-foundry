// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { CryticAsserts } from "@chimera/CryticAsserts.sol";
import { TargetFunctions } from "./TargetFunctions.sol";

// Echidna and Medusa start here, Foundry starts at CryticToFoundry
contract CryticTester is TargetFunctions, CryticAsserts {
    constructor() payable {
        setup();
    }
}
