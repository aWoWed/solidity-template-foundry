// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { Test } from "forge-std/Test.sol";

// plain Solidity with unchecked blocks, no assembly
// asserts never call fail()
abstract contract MathHelpers is Test {
    function _mulDivDownRef(uint256 x, uint256 y, uint256 d) internal pure returns (uint256) {
        return x * y / d;
    }

    // the + 1 can't overflow, a remainder means d >= 2
    function _mulDivUpRef(uint256 x, uint256 y, uint256 d) internal pure returns (uint256) {
        uint256 product = x * y;
        return product / d + (product % d == 0 ? 0 : 1);
    }

    function _mulOverflows(uint256 x, uint256 y) internal pure returns (bool) {
        return x != 0 && y > type(uint256).max / x;
    }

    // 512-bit compare: passes iff actual * d <= x * y < actual * d + d
    // fails if the floor doesn't fit
    function _assertRoundedDown(uint256 actual, uint256 x, uint256 y, uint256 d) internal pure {
        assertTrue(d != 0, "MathHelpers: d == 0");
        (uint256 pHi, uint256 pLo) = _mul512(x, y);
        (uint256 aHi, uint256 aLo) = _mul512(actual, d);
        (uint256 bHi, uint256 bLo) = _add512(aHi, aLo, d);
        assertTrue(!_lt512(pHi, pLo, aHi, aLo) && _lt512(pHi, pLo, bHi, bLo), "MathHelpers: not rounded down");
    }

    // 512-bit compare: passes iff x * y <= actual * d < x * y + d
    // fails if the ceiling doesn't fit
    function _assertRoundedUp(uint256 actual, uint256 x, uint256 y, uint256 d) internal pure {
        assertTrue(d != 0, "MathHelpers: d == 0");
        (uint256 pHi, uint256 pLo) = _mul512(x, y);
        (uint256 aHi, uint256 aLo) = _mul512(actual, d);
        (uint256 bHi, uint256 bLo) = _add512(pHi, pLo, d);
        assertTrue(!_lt512(aHi, aLo, pHi, pLo) && _lt512(aHi, aLo, bHi, bLo), "MathHelpers: not rounded up");
    }

    // panics 0x11 when 10 ** diff (diff >= 78) or the product overflows
    function _scaleDecimals(uint256 amount, uint8 fromDecimals, uint8 toDecimals, bool roundUp)
        internal
        pure
        returns (uint256)
    {
        if (toDecimals == fromDecimals) return amount;
        if (toDecimals > fromDecimals) return amount * 10 ** (toDecimals - fromDecimals);
        uint256 unit = 10 ** (fromDecimals - toDecimals);
        return amount / unit + (roundUp && amount % unit != 0 ? 1 : 0);
    }

    // hi from CRT: product mod 2^256 and mod 2^256 - 1
    function _mul512(uint256 a, uint256 b) private pure returns (uint256 hi, uint256 lo) {
        unchecked {
            lo = a * b;
            uint256 mm = mulmod(a, b, type(uint256).max);
            hi = mm - lo - (mm < lo ? 1 : 0);
        }
    }

    // carry fits: inputs <= (2^256 - 1)^2, hi <= 2^256 - 2
    function _add512(uint256 hi, uint256 lo, uint256 b) private pure returns (uint256 sumHi, uint256 sumLo) {
        unchecked {
            sumLo = lo + b;
            sumHi = hi + (sumLo < lo ? 1 : 0);
        }
    }

    function _lt512(uint256 aHi, uint256 aLo, uint256 bHi, uint256 bLo) private pure returns (bool) {
        return aHi < bHi || (aHi == bHi && aLo < bLo);
    }
}
