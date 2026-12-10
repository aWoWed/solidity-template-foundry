// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { stdError } from "forge-std/StdError.sol";
import { BaseTest } from "../setup/BaseTest.sol";
import { RoundingExample } from "../mocks/RoundingExample.sol";

// the math helpers on a small contract: reference formulas, the overflow branch, the 512-bit asserts
contract RoundingExampleTest is BaseTest {
    uint256 internal constant M = type(uint256).max;
    uint256 internal constant BPS = 10_000;

    RoundingExample internal example;

    function setUp() public {
        example = new RoundingExample();
    }

    function test_payout_roundsDown() public view {
        assertEq(example.payout(100, 1, 3), 33);
        assertEq(example.payout(100, 2, 3), 66);
        assertEq(example.payout(100, 3, 3), 100);
    }

    function test_fee_roundsUp() public view {
        assertEq(example.fee(10_000, 30), 30);
        assertEq(example.fee(10_001, 30), 31);
        assertEq(example.fee(1, 1), 1);
        assertEq(example.fee(0, 30), 0);
    }

    function testFuzz_payout_matchesReference(uint256 assets, uint256 shares, uint256 totalShares) public {
        totalShares = bound(totalShares, 1, M);

        // checked math reverts on the product, even when the quotient would fit
        if (_mulOverflows(assets, shares)) {
            vm.expectRevert(stdError.arithmeticError);
            example.payout(assets, shares, totalShares);
            return;
        }

        uint256 paid = example.payout(assets, shares, totalShares);

        assertEq(paid, _mulDivDownRef(assets, shares, totalShares));
        _assertRoundedDown(paid, assets, shares, totalShares);
    }

    function testFuzz_fee_matchesReference(uint256 amount, uint256 feeBps) public {
        if (_mulOverflows(amount, feeBps)) {
            vm.expectRevert(stdError.arithmeticError);
            example.fee(amount, feeBps);
            return;
        }

        uint256 charged = example.fee(amount, feeBps);

        assertEq(charged, _mulDivUpRef(amount, feeBps, BPS));
        _assertRoundedUp(charged, amount, feeBps, BPS);
        // ceil minus floor is 1 unless the division is exact
        assertEq(charged - _mulDivDownRef(amount, feeBps, BPS), mulmod(amount, feeBps, BPS) == 0 ? 0 : 1);
    }

    function testFuzz_scale_matchesReference(uint256 amount, uint8 fromDecimals, uint8 toDecimals) public view {
        fromDecimals = uint8(bound(fromDecimals, 0, 77));
        toDecimals = uint8(bound(toDecimals, 0, 77));
        if (toDecimals > fromDecimals) amount = bound(amount, 0, M / 10 ** (toDecimals - fromDecimals));

        uint256 scaled = example.scale(amount, fromDecimals, toDecimals);

        assertEq(scaled, _scaleDecimals(amount, fromDecimals, toDecimals, false));
        if (fromDecimals > toDecimals) _assertRoundedDown(scaled, amount, 1, 10 ** (fromDecimals - toDecimals));
    }
}
