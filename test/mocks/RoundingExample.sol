// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

// DELETE-ME example for the math helpers
contract RoundingExample {
    uint256 internal constant BPS = 10_000;

    // a user receives this, so it rounds down
    function payout(uint256 assets, uint256 shares, uint256 totalShares) external pure returns (uint256) {
        return assets * shares / totalShares;
    }

    // a user pays this, so it rounds up
    function fee(uint256 amount, uint256 feeBps) external pure returns (uint256) {
        uint256 product = amount * feeBps;
        return product / BPS + (product % BPS == 0 ? 0 : 1);
    }

    // converts between token decimals, rounds down when digits are dropped
    function scale(uint256 amount, uint8 fromDecimals, uint8 toDecimals) external pure returns (uint256) {
        if (toDecimals >= fromDecimals) return amount * 10 ** (toDecimals - fromDecimals);
        return amount / 10 ** (fromDecimals - toDecimals);
    }
}
