// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { SampleVault } from "../../src/SampleVault.sol";

// read-only reentrancy probe: reads the vault's views mid-withdraw
contract ViewProbeReceiver {
    SampleVault public immutable VAULT;

    bool public probed;
    uint256 public seenTotalDeposits;
    uint256 public seenVaultBalance;

    constructor(SampleVault vault) {
        VAULT = vault;
    }

    function deposit() external payable {
        VAULT.deposit{ value: msg.value }();
    }

    function withdraw(uint256 amount) external {
        VAULT.withdraw(amount);
    }

    receive() external payable {
        probed = true;
        seenTotalDeposits = VAULT.totalDeposits();
        seenVaultBalance = address(VAULT).balance;
    }
}
