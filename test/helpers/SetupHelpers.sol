// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { Test } from "forge-std/Test.sol";

abstract contract SetupHelpers is Test {
    function _makeUser(string memory name, uint256 balance) internal returns (address user) {
        user = makeAddr(name);
        vm.deal(user, balance);
    }
}
