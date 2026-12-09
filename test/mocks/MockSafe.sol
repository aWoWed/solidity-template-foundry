// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

// fake Safe: just the two views the shape check reads
contract MockSafe {
    uint256 private _threshold;
    address[] private _owners;

    constructor(uint256 threshold, address[] memory owners) {
        _threshold = threshold;
        _owners = owners;
    }

    function getThreshold() external view returns (uint256) {
        return _threshold;
    }

    function getOwners() external view returns (address[] memory) {
        return _owners;
    }
}
