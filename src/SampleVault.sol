// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

import { ISampleVault } from "./interfaces/ISampleVault.sol";

/// @title SampleVault (DELETE-ME example)
/// @notice Minimal ETH vault for the template's tools to check
/// @dev No reentrancy guard: `withdraw` debits the balance before it sends ETH
contract SampleVault is ISampleVault {
    mapping(address account => uint256 balance) private _balances;
    uint256 private _totalDeposits;
    address private _owner;
    bool private _depositsPaused;
    address private _pendingOwner;

    modifier onlyOwner() {
        _checkOwner();
        _;
    }

    /// @param initialPendingOwner The first pending owner, normally a Safe
    constructor(address initialPendingOwner) {
        if (initialPendingOwner == address(0)) revert ZeroAddress();
        _pendingOwner = initialPendingOwner;
        emit OwnershipTransferStarted(address(0), initialPendingOwner);
    }

    /// @inheritdoc ISampleVault
    function deposit() external payable {
        if (_depositsPaused) revert DepositsArePaused();
        if (msg.value == 0) revert ZeroAmount();
        _balances[msg.sender] += msg.value;
        _totalDeposits += msg.value;
        emit Deposited(msg.sender, msg.value);
    }

    /// @inheritdoc ISampleVault
    /// @dev Ignores the pause flag, so the owner can't block withdrawals.
    /// A depositor that can't receive ETH can't withdraw.
    function withdraw(uint256 amount) external {
        if (amount == 0) revert ZeroAmount();
        uint256 balance = _balances[msg.sender];
        if (amount > balance) revert InsufficientBalance(amount, balance);

        _balances[msg.sender] = balance - amount;
        _totalDeposits -= amount;
        emit Withdrawn(msg.sender, amount);

        // slither-disable-next-line low-level-calls -- ETH payout after checks and effects. A failed transfer reverts
        (bool ok,) = msg.sender.call{ value: amount }("");
        if (!ok) revert EthTransferFailed();
    }

    // slither-disable-start missing-zero-check -- address(0) cancels a pending transfer
    /// @inheritdoc ISampleVault
    // forge-lint: disable-next-line(missing-zero-check) -- address(0) is the documented way to cancel a transfer
    function transferOwnership(address newOwner) external onlyOwner {
        _pendingOwner = newOwner;
        emit OwnershipTransferStarted(_owner, newOwner);
    }

    // slither-disable-end missing-zero-check

    /// @inheritdoc ISampleVault
    function acceptOwnership() external {
        address pending = _pendingOwner;
        if (msg.sender != pending) revert Unauthorized(msg.sender);
        address previous = _owner;
        _owner = pending;
        delete _pendingOwner;
        emit OwnershipTransferred(previous, pending);
    }

    /// @inheritdoc ISampleVault
    function setDepositsPaused(bool paused) external onlyOwner {
        _depositsPaused = paused;
        emit DepositsPausedSet(paused);
    }

    /// @inheritdoc ISampleVault
    function balanceOf(address account) external view returns (uint256) {
        return _balances[account];
    }

    /// @inheritdoc ISampleVault
    function totalDeposits() external view returns (uint256) {
        return _totalDeposits;
    }

    /// @inheritdoc ISampleVault
    function owner() external view returns (address) {
        return _owner;
    }

    /// @inheritdoc ISampleVault
    function pendingOwner() external view returns (address) {
        return _pendingOwner;
    }

    /// @inheritdoc ISampleVault
    function depositsPaused() external view returns (bool) {
        return _depositsPaused;
    }

    function _checkOwner() private view {
        if (msg.sender != _owner) revert Unauthorized(msg.sender);
    }
}
