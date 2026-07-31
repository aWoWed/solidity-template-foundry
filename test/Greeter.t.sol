// SPDX-License-Identifier: MIT
pragma solidity 0.8.36;

import { Test } from "forge-std/Test.sol";
import { Greeter, GreeterError } from "../src/Greeter.sol";

contract GreeterTest is Test {
    Greeter internal greeter;
    string internal constant INITIAL_GREETING = "Hello world!";

    function setUp() public {
        greeter = new Greeter(INITIAL_GREETING);
    }

    function test_ConstructorSetsGreeting() public view {
        assertEq(greeter.getGreeting(), INITIAL_GREETING);
    }

    function test_SetGreetingUpdatesGreeting() public {
        greeter.setGreeting("gm");
        assertEq(greeter.getGreeting(), "gm");
    }

    function test_SetGreetingEmitsEvent() public {
        vm.expectEmit(false, false, false, true, address(greeter));
        emit Greeter.GreetingChanged(INITIAL_GREETING, "gm");
        greeter.setGreeting("gm");
    }

    function test_ThrowErrorReverts() public {
        vm.expectRevert(GreeterError.selector);
        greeter.throwError();
    }

    function testFuzz_SetGreeting(string memory newGreeting) public {
        greeter.setGreeting(newGreeting);
        assertEq(greeter.getGreeting(), newGreeting);
    }
}
