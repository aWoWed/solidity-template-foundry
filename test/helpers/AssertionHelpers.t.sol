// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { AssertionHelpers } from "./AssertionHelpers.sol";
import { BaseTest } from "../setup/BaseTest.sol";

// external wrapper for vm.expectRevert
contract AssertionHelpersHarness is AssertionHelpers {
    function assertEventNotEmitted(address emitter, bytes32 topic0) external view {
        _assertEventNotEmitted(emitter, topic0);
    }
}

contract AssertionHelpersTest is BaseTest {
    event Ping(uint256 value);
    event Pong(uint256 value);

    AssertionHelpersHarness internal harness;

    function setUp() public {
        harness = new AssertionHelpersHarness();
    }

    function test_assertEventNotEmitted_passesOnOtherEvent() public {
        vm.recordLogs();
        emit Ping(1);

        _assertEventNotEmitted(address(this), Pong.selector);
    }

    function test_assertEventNotEmitted_passesOnOtherEmitter() public {
        vm.recordLogs();
        emit Ping(1);

        _assertEventNotEmitted(address(harness), Ping.selector);
    }

    function test_assertEventNotEmitted_failsWhenEmitted() public {
        vm.recordLogs();
        emit Pong(1);
        emit Ping(2);

        vm.expectRevert(bytes("AssertionHelpers: event emitted"));
        harness.assertEventNotEmitted(address(this), Ping.selector);
    }
}
