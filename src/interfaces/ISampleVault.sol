// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

/// @title ISampleVault (DELETE-ME example)
/// @notice Interface for SampleVault: errors, events and external functions
interface ISampleVault {
    /// @notice The amount to deposit or withdraw is zero.
    error ZeroAmount();
    /// @notice The constructor got `address(0)` as the pending owner.
    error ZeroAddress();
    /// @notice The caller asked to withdraw more than its balance.
    /// @param requested The amount asked for.
    /// @param available The caller's balance.
    error InsufficientBalance(uint256 requested, uint256 available);
    /// @notice The owner has paused deposits.
    error DepositsArePaused();
    /// @notice `caller` may not call this function.
    error Unauthorized(address caller);
    /// @notice The ETH transfer to the caller failed.
    error EthTransferFailed();

    /// @notice `account` deposited `amount` wei.
    event Deposited(address indexed account, uint256 amount);
    /// @notice `account` withdrew `amount` wei.
    event Withdrawn(address indexed account, uint256 amount);
    /// @notice The owner set the deposit pause flag to `paused`.
    event DepositsPausedSet(bool paused);
    /// @notice `previousOwner` nominated `newOwner`. A `newOwner` of `address(0)` cancels a pending transfer.
    event OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner);
    /// @notice Ownership moved from `previousOwner` to `newOwner`.
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

    /// @notice Credits `msg.value` to the caller.
    function deposit() external payable;

    /// @notice Sends `amount` wei of the caller's balance back to the caller.
    function withdraw(uint256 amount) external;

    /// @notice Nominates `newOwner` as pending owner. Passing `address(0)` cancels a pending transfer.
    function transferOwnership(address newOwner) external;

    /// @notice Completes a two-step transfer. Only the pending owner can call it.
    function acceptOwnership() external;

    /// @notice Pauses or unpauses deposits. Withdrawals are unaffected.
    /// @param paused True to pause deposits, false to resume them.
    function setDepositsPaused(bool paused) external;

    /// @notice The deposited balance of `account`, in wei.
    function balanceOf(address account) external view returns (uint256);

    /// @notice The sum of all deposited balances, in wei.
    function totalDeposits() external view returns (uint256);

    /// @notice The current owner, or `address(0)` until the first pending owner accepts.
    function owner() external view returns (address);

    /// @notice The nominated owner, or `address(0)` when no transfer is pending.
    function pendingOwner() external view returns (address);

    /// @notice Whether deposits are paused.
    function depositsPaused() external view returns (bool);
}
