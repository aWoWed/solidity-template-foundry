// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { Test } from "forge-std/Test.sol";
import { Vm } from "forge-std/Vm.sol";

// asserts forge-std lacks, they revert and never call fail()
abstract contract AssertionHelpers is Test {
    // consumes vm.getRecordedLogs(), call vm.recordLogs() first
    function _assertEventNotEmitted(address emitter, bytes32 topic0) internal view {
        Vm.Log[] memory logs = vm.getRecordedLogs();
        for (uint256 k; k < logs.length; ++k) {
            assertFalse(
                logs[k].emitter == emitter && logs[k].topics.length > 0 && logs[k].topics[0] == topic0,
                "AssertionHelpers: event emitted"
            );
        }
    }
}
