// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { BaseTest } from "../setup/BaseTest.sol";

contract SetupHelpersTest is BaseTest {
    function test_makeUser_fundsAndLabels() public {
        address user = _makeUser("dave", 7 ether);

        assertEq(vm.getLabel(user), "dave");
        assertEq(user.balance, 7 ether);
        assertEq(user, makeAddr("dave"));
    }
}
