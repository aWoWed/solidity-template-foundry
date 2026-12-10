// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { stdError } from "forge-std/StdError.sol";
import { MathHelpers } from "./MathHelpers.sol";
import { BaseTest } from "../setup/BaseTest.sol";

// external wrappers for vm.expectRevert
contract MathHelpersHarness is MathHelpers {
    function mulDivDownRef(uint256 x, uint256 y, uint256 d) external pure returns (uint256) {
        return _mulDivDownRef(x, y, d);
    }

    function mulDivUpRef(uint256 x, uint256 y, uint256 d) external pure returns (uint256) {
        return _mulDivUpRef(x, y, d);
    }

    function mulOverflows(uint256 x, uint256 y) external pure returns (bool) {
        return _mulOverflows(x, y);
    }

    function assertRoundedDown(uint256 actual, uint256 x, uint256 y, uint256 d) external pure {
        _assertRoundedDown(actual, x, y, d);
    }

    function assertRoundedUp(uint256 actual, uint256 x, uint256 y, uint256 d) external pure {
        _assertRoundedUp(actual, x, y, d);
    }

    function scaleDecimals(uint256 amount, uint8 fromDecimals, uint8 toDecimals, bool roundUp)
        external
        pure
        returns (uint256)
    {
        return _scaleDecimals(amount, fromDecimals, toDecimals, roundUp);
    }
}

contract MathHelpersTest is BaseTest {
    uint256 internal constant M = type(uint256).max;

    bytes internal constant NOT_ROUNDED_DOWN = "MathHelpers: not rounded down";
    bytes internal constant NOT_ROUNDED_UP = "MathHelpers: not rounded up";
    bytes internal constant ZERO_DIVISOR = "MathHelpers: d == 0";

    // wide vectors (x * y > 2^256), arbitrary-precision expected values
    uint256 internal constant V3_FLOOR = 0x6db6db6db6db6db6db6db6db6db6db6db6db6db6db6db6db6db6db6db6db6db6;
    uint256 internal constant V4_X = 2 ** 200 + 1;
    uint256 internal constant V4_Y = 2 ** 100 + 3;
    uint256 internal constant V4_D = 2 ** 60 + 7;
    uint256 internal constant V4_FLOOR = 0xffffffffffffff9000000000300030ffffffffeaffea9000010009300960;
    // V7: x * y = 2^258 - 2, at d = 4 floor M, ceiling 2^256
    uint256 internal constant V7_X = 618_298_780_995_040_089_266_257_453_058_982_480_847;
    uint256 internal constant V7_Y = 749_101_197_003_621_873_163_553_260_192_626_362_786;

    MathHelpersHarness internal harness;

    function setUp() public {
        harness = new MathHelpersHarness();
    }

    function test_mulDivRef_knownValues() public pure {
        assertEq(_mulDivDownRef(7, 3, 2), 10);
        assertEq(_mulDivDownRef(6, 4, 3), 8);
        assertEq(_mulDivDownRef(1, 1, M), 0);

        assertEq(_mulDivUpRef(7, 3, 2), 11);
        assertEq(_mulDivUpRef(6, 4, 3), 8);
        assertEq(_mulDivUpRef(1, 1, M), 1);
    }

    function test_mulDivRef_revertsWith_DivisionError() public {
        vm.expectRevert(stdError.divisionError);
        harness.mulDivDownRef(1, 1, 0);
        vm.expectRevert(stdError.divisionError);
        harness.mulDivUpRef(1, 1, 0);
    }

    function test_mulDivRef_revertsWith_ArithmeticError() public {
        vm.expectRevert(stdError.arithmeticError);
        harness.mulDivDownRef(M, 2, 1);
        vm.expectRevert(stdError.arithmeticError);
        harness.mulDivUpRef(M, 2, 1);
    }

    function testFuzz_mulDivRef_upMinusDownIsZeroOrOne(uint256 x, uint256 y, uint256 d) public pure {
        d = bound(d, 1, M);
        y = x == 0 ? y : bound(y, 0, M / x);

        uint256 down = _mulDivDownRef(x, y, d);
        uint256 up = _mulDivUpRef(x, y, d);

        assertEq(up - down, mulmod(x, y, d) == 0 ? 0 : 1);
    }

    function test_mulOverflows_knownValues() public pure {
        assertFalse(_mulOverflows(0, M));
        assertFalse(_mulOverflows(M, 0));
        assertFalse(_mulOverflows(M, 1));
        assertTrue(_mulOverflows(M, 2));
        assertFalse(_mulOverflows(2 ** 128 - 1, 2 ** 128 + 1)); // the product is exactly M
        assertTrue(_mulOverflows(2 ** 128, 2 ** 128));
    }

    function testFuzz_mulOverflows_matchesUncheckedProduct(uint256 x, uint256 y) public view {
        uint256 product;
        unchecked {
            product = x * y;
        }

        assertEq(harness.mulOverflows(x, y), x != 0 && product / x != y);
    }

    function testFuzz_assertRounded_matchesReference(uint256 x, uint256 y, uint256 d) public pure {
        d = bound(d, 1, M);
        y = x == 0 ? y : bound(y, 0, M / x);

        _assertRoundedDown(_mulDivDownRef(x, y, d), x, y, d);
        _assertRoundedUp(_mulDivUpRef(x, y, d), x, y, d);
    }

    function test_assertRounded_exactOnWideVectors() public pure {
        // V1: 2^255 * 6 / 4 divides exactly
        _assertRoundedDown(3 * 2 ** 254, 2 ** 255, 6, 4);
        _assertRoundedUp(3 * 2 ** 254, 2 ** 255, 6, 4);
        // V2: M * M / M divides exactly
        _assertRoundedDown(M, M, M, M);
        _assertRoundedUp(M, M, M, M);
        // V3
        _assertRoundedDown(V3_FLOOR, M, 3, 7);
        _assertRoundedUp(V3_FLOOR + 1, M, 3, 7);
        // V4: a product near 2^300 over a divisor near 2^60
        _assertRoundedDown(V4_FLOOR, V4_X, V4_Y, V4_D);
        _assertRoundedUp(V4_FLOOR + 1, V4_X, V4_Y, V4_D);
        // V7: floor is M, the ceiling overflows (test_assertRounded_failsWhenQuotientOverflows)
        _assertRoundedDown(M, V7_X, V7_Y, 4);
    }

    function testFuzz_assertRounded_failsWhenOffByOne(uint256 x, uint256 y, uint256 d) public {
        d = bound(d, 1, M);
        y = x == 0 ? y : bound(y, 0, M / x);
        uint256 down = _mulDivDownRef(x, y, d);
        uint256 up = _mulDivUpRef(x, y, d);

        if (down < M) {
            vm.expectRevert(NOT_ROUNDED_DOWN);
            harness.assertRoundedDown(down + 1, x, y, d);
        }
        if (down > 0) {
            vm.expectRevert(NOT_ROUNDED_DOWN);
            harness.assertRoundedDown(down - 1, x, y, d);
        }

        if (up < M) {
            vm.expectRevert(NOT_ROUNDED_UP);
            harness.assertRoundedUp(up + 1, x, y, d);
        }
        if (up > 0) {
            vm.expectRevert(NOT_ROUNDED_UP);
            harness.assertRoundedUp(up - 1, x, y, d);
        }
    }

    function test_assertRounded_failsWhenOffByOneOnWideVectors() public {
        vm.expectRevert(NOT_ROUNDED_DOWN);
        harness.assertRoundedDown(V3_FLOOR + 1, M, 3, 7);
        vm.expectRevert(NOT_ROUNDED_DOWN);
        harness.assertRoundedDown(V3_FLOOR - 1, M, 3, 7);
        vm.expectRevert(NOT_ROUNDED_UP);
        harness.assertRoundedUp(V3_FLOOR + 2, M, 3, 7);
        vm.expectRevert(NOT_ROUNDED_UP);
        harness.assertRoundedUp(V3_FLOOR, M, 3, 7);

        vm.expectRevert(NOT_ROUNDED_DOWN);
        harness.assertRoundedDown(V4_FLOOR + 1, V4_X, V4_Y, V4_D);
        vm.expectRevert(NOT_ROUNDED_DOWN);
        harness.assertRoundedDown(V4_FLOOR - 1, V4_X, V4_Y, V4_D);
        vm.expectRevert(NOT_ROUNDED_UP);
        harness.assertRoundedUp(V4_FLOOR + 2, V4_X, V4_Y, V4_D);
        vm.expectRevert(NOT_ROUNDED_UP);
        harness.assertRoundedUp(V4_FLOOR, V4_X, V4_Y, V4_D);
    }

    function test_assertRounded_failsWhenQuotientOverflows() public {
        // V5: 2^255 * 2^255 / 1 is 2^510
        vm.expectRevert(NOT_ROUNDED_DOWN);
        harness.assertRoundedDown(M, 2 ** 255, 2 ** 255, 1);
        vm.expectRevert(NOT_ROUNDED_DOWN);
        harness.assertRoundedDown(0, 2 ** 255, 2 ** 255, 1);
        vm.expectRevert(NOT_ROUNDED_UP);
        harness.assertRoundedUp(M, 2 ** 255, 2 ** 255, 1);
        vm.expectRevert(NOT_ROUNDED_UP);
        harness.assertRoundedUp(0, 2 ** 255, 2 ** 255, 1);

        // V6: M * M / (M - 1) floors to 2^256
        vm.expectRevert(NOT_ROUNDED_DOWN);
        harness.assertRoundedDown(M, M, M, M - 1);
        vm.expectRevert(NOT_ROUNDED_DOWN);
        harness.assertRoundedDown(0, M, M, M - 1);
        vm.expectRevert(NOT_ROUNDED_UP);
        harness.assertRoundedUp(M, M, M, M - 1);
        vm.expectRevert(NOT_ROUNDED_UP);
        harness.assertRoundedUp(0, M, M, M - 1);

        // V7: the ceiling is 2^256
        vm.expectRevert(NOT_ROUNDED_UP);
        harness.assertRoundedUp(M, V7_X, V7_Y, 4);
    }

    function test_assertRounded_failsOnZeroDivisor() public {
        vm.expectRevert(ZERO_DIVISOR);
        harness.assertRoundedDown(0, 0, 0, 0);
        vm.expectRevert(ZERO_DIVISOR);
        harness.assertRoundedUp(0, 0, 0, 0);
    }

    function test_scaleDecimals_knownValues() public pure {
        assertEq(_scaleDecimals(1234, 6, 6, true), 1234);
        assertEq(_scaleDecimals(1e6, 6, 18, false), 1e18);
        assertEq(_scaleDecimals(1e6, 6, 18, true), 1e18);
        assertEq(_scaleDecimals(1, 0, 77, false), 1e77);
        assertEq(_scaleDecimals(1.5e18, 18, 6, true), 1.5e6);
        assertEq(_scaleDecimals(1.5e18 + 1, 18, 6, false), 1.5e6);
        assertEq(_scaleDecimals(1.5e18 + 1, 18, 6, true), 1.5e6 + 1);
        assertEq(_scaleDecimals(1, 18, 0, false), 0);
        assertEq(_scaleDecimals(1, 18, 0, true), 1);
    }

    function test_scaleDecimals_revertsWith_ArithmeticError() public {
        // 10 ** 78 overflows in either direction
        vm.expectRevert(stdError.arithmeticError);
        harness.scaleDecimals(1, 0, 78, false);
        vm.expectRevert(stdError.arithmeticError);
        harness.scaleDecimals(1, 78, 0, true);
        // the product overflows
        vm.expectRevert(stdError.arithmeticError);
        harness.scaleDecimals(M / 1e12 + 1, 6, 18, false);
    }

    function testFuzz_scaleDecimals_roundTrip(uint256 amount, uint8 low, uint8 high, bool roundUp) public pure {
        low = uint8(bound(low, 0, 77));
        high = uint8(bound(high, low, 77));
        amount = bound(amount, 0, M / 10 ** (high - low));

        uint256 scaled = _scaleDecimals(amount, low, high, roundUp);

        assertEq(_scaleDecimals(scaled, high, low, roundUp), amount);
    }

    function testFuzz_scaleDecimals_ceilMinusFloorIsZeroOrOne(uint256 amount, uint8 fromDecimals, uint8 toDecimals)
        public
        pure
    {
        fromDecimals = uint8(bound(fromDecimals, 0, 77));
        toDecimals = uint8(bound(toDecimals, 0, 77));
        if (toDecimals > fromDecimals) amount = bound(amount, 0, M / 10 ** (toDecimals - fromDecimals));

        uint256 down = _scaleDecimals(amount, fromDecimals, toDecimals, false);
        uint256 up = _scaleDecimals(amount, fromDecimals, toDecimals, true);

        bool inexact = fromDecimals > toDecimals && amount % 10 ** (fromDecimals - toDecimals) != 0;
        assertEq(up - down, inexact ? 1 : 0);
    }
}
