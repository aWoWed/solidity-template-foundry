// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { SampleVault } from "../../src/SampleVault.sol";

contract RejectingReceiver {
    error EthRejected();

    SampleVault public immutable VAULT;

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
        revert EthRejected();
    }
}
