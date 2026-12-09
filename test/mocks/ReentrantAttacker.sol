// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { SampleVault } from "../../src/SampleVault.sol";

// receive() re-enters withdraw once, records the outcome without bubbling
contract ReentrantAttacker {
    SampleVault public immutable VAULT;

    uint256 public reenterAmount;
    bool public reentered;
    bool public reentryOk;
    bytes public reentryRevertData;

    constructor(SampleVault vault) {
        VAULT = vault;
    }

    function deposit() external payable {
        VAULT.deposit{ value: msg.value }();
    }

    function attack(uint256 amount, uint256 amountOnReentry) external {
        reenterAmount = amountOnReentry;
        VAULT.withdraw(amount);
    }

    receive() external payable {
        if (reentered) return;
        reentered = true;
        (reentryOk, reentryRevertData) = address(VAULT).call(abi.encodeCall(SampleVault.withdraw, (reenterAmount)));
    }
}
