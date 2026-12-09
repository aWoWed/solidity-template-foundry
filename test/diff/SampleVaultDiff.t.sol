// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { Test } from "forge-std/Test.sol";
import { SampleVault } from "../../src/SampleVault.sol";

// differential fuzz against reference-model/vault_model.py
// needs ffi (diff profile)
contract SampleVaultDiffTest is Test {
    // mirrors the model's input
    struct Op {
        // 0 deposit, 1 withdraw, 2 owner pause, 3 actor pause
        uint8 kind;
        uint8 actor;
        uint256 amount;
        bool flag;
    }

    address internal constant OWNER = address(0xA11CE);
    uint256 internal constant MAX_OPS = 16;
    uint256 internal constant MAX_AMOUNT = 1000 ether;

    SampleVault internal vault;
    address[3] internal actors = [address(0x10000), address(0x20000), address(0x30000)];

    function setUp() public {
        vault = new SampleVault(OWNER);
        vm.prank(OWNER);
        vault.acceptOwnership();
        for (uint256 k; k < actors.length; ++k) {
            // Deposits of "the current balance" can double a balance each step, so fund far beyond 16 ops.
            vm.deal(actors[k], type(uint128).max);
        }
    }

    function testDiff_OpSequence(uint256[16] memory seeds, uint8 len) public {
        uint256 n = bound(len, 1, MAX_OPS);
        Op[] memory ops = new Op[](n);
        bool[] memory oks = new bool[](n);
        for (uint256 k; k < n; ++k) {
            uint256 s = seeds[k];
            Op memory op = Op({ kind: uint8(s % 4), actor: uint8((s >> 8) % 3), amount: 0, flag: (s >> 16) & 1 == 1 });
            op.amount = _amount(s >> 24, vault.balanceOf(actors[op.actor]));
            ops[k] = op;
            oks[k] = _apply(op);
        }

        string[] memory cmd = new string[](3);
        cmd[0] = "python3";
        cmd[1] = "reference-model/vault_model.py";
        cmd[2] = vm.toString(abi.encode(ops));
        (uint256[3] memory balances, uint256 total, bool[] memory modelOks) =
            abi.decode(vm.ffi(cmd), (uint256[3], uint256, bool[]));

        for (uint256 k; k < actors.length; ++k) {
            assertEq(vault.balanceOf(actors[k]), balances[k], "balance differs from the model");
        }
        assertEq(vault.totalDeposits(), total, "totalDeposits differs from the model");
        assertEq(address(vault).balance, total, "ETH held differs from the model's total");
        assertEq(modelOks.length, n, "model returned a different number of results");
        for (uint256 k; k < n; ++k) {
            assertEq(oks[k], modelOks[k], string.concat("op ", vm.toString(k), " success differs from the model"));
        }
    }

    function _amount(uint256 s, uint256 balance) internal pure returns (uint256) {
        uint256 pick = s % 8;
        if (pick == 0) return 0;
        if (pick == 1) return balance;
        if (pick == 2) return balance + 1;
        return (s >> 3) % MAX_AMOUNT + 1;
    }

    function _apply(Op memory op) internal returns (bool ok) {
        address actor = actors[op.actor];
        if (op.kind == 0) {
            vm.prank(actor);
            try vault.deposit{ value: op.amount }() {
                return true;
            } catch {
                return false;
            }
        }
        if (op.kind == 1) {
            vm.prank(actor);
            try vault.withdraw(op.amount) {
                return true;
            } catch {
                return false;
            }
        }
        vm.prank(op.kind == 2 ? OWNER : actor);
        try vault.setDepositsPaused(op.flag) {
            return true;
        } catch {
            return false;
        }
    }
}
