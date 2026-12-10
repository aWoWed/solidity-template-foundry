// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { BaseTest } from "./BaseTest.sol";
import { SampleVault } from "../../src/SampleVault.sol";

// rewrite for your own contracts, keep BaseTest
abstract contract VaultFixture is BaseTest {
    address internal constant SAFE = address(0x5AFE);

    SampleVault internal vault;

    function setUp() public virtual {
        vm.label(SAFE, "SAFE");
        vault = new SampleVault(SAFE);
        vm.label(address(vault), "vault");
        uint256 funding = _actorFunding();
        alice = _makeUser("alice", funding);
        bob = _makeUser("bob", funding);
        carol = _makeUser("carol", funding);
    }

    function _actorFunding() internal pure virtual returns (uint256) {
        return ACTOR_FUNDING;
    }

    function _deposit(address account, uint256 amount) internal {
        vm.prank(account);
        vault.deposit{ value: amount }();
    }

    function _acceptOwnership() internal {
        vm.prank(SAFE);
        vault.acceptOwnership();
    }

    function _acceptOwnershipAndPause() internal {
        _acceptOwnership();
        vm.prank(SAFE);
        vault.setDepositsPaused(true);
    }
}
