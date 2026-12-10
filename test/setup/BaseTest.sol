// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { Test } from "forge-std/Test.sol";
import { CommonHelpers } from "../helpers/CommonHelpers.sol";

// base for the forge suites outside test/recon
// actors are field initializers, so they are set and labelled before any setUp runs
abstract contract BaseTest is Test, CommonHelpers {
    uint256 internal constant ACTOR_FUNDING = 100 ether;

    address internal alice = makeAddr("alice");
    address internal bob = makeAddr("bob");
    address internal carol = makeAddr("carol");
}
