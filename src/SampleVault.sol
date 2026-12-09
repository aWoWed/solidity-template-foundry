// SPDX-License-Identifier: MIT
pragma solidity 0.8.39;

/// @title SampleVault (DELETE-ME example)
/// @notice Minimal ETH vault for the template's tools to check
/// @dev No reentrancy guard: `withdraw` debits the balance before it sends ETH
contract SampleVault {
    mapping(address account => uint256 balance) private _balances;
    uint256 private _totalDeposits;
    address private _owner;
    bool private _depositsPaused;
    address private _pendingOwner;

    error ZeroAmount();
    error ZeroAddress();
    /// @param requested The amount asked for.
    /// @param available The caller's balance.
    error InsufficientBalance(uint256 requested, uint256 available);
    error DepositsArePaused();
    error Unauthorized(address caller);
    error EthTransferFailed();

    /// @notice `account` deposited `amount` wei.
    event Deposited(address indexed account, uint256 amount);
    /// @notice `account` withdrew `amount` wei.
    event Withdrawn(address indexed account, uint256 amount);
    /// @notice The owner set the deposit pause flag to `paused`.
    event DepositsPausedSet(bool paused);
    /// @notice `previousOwner` nominated `newOwner`; `newOwner == address(0)` cancels a pending transfer.
    event OwnershipTransferStarted(address indexed previousOwner, address indexed newOwner);
    /// @notice Ownership moved from `previousOwner` to `newOwner`.
    event OwnershipTransferred(address indexed previousOwner, address indexed newOwner);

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

    /// @notice Credits `msg.value` to the caller.
    function deposit() external payable {
        if (_depositsPaused) revert DepositsArePaused();
        if (msg.value == 0) revert ZeroAmount();
        _balances[msg.sender] += msg.value;
        _totalDeposits += msg.value;
        emit Deposited(msg.sender, msg.value);
    }

    /// @notice Sends `amount` wei of the caller's balance back to the caller.
    /// @dev Ignores the pause flag, so the owner can't block withdrawals.
    /// A depositor that can't receive ETH can't withdraw.
    /// @param amount The amount to withdraw, in wei.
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
    /// @notice Nominates `newOwner` as pending owner. Passing `address(0)` cancels a pending transfer.
    // forge-lint: disable-next-line(missing-zero-check) -- address(0) is the documented way to cancel a transfer
    function transferOwnership(address newOwner) external onlyOwner {
        _pendingOwner = newOwner;
        emit OwnershipTransferStarted(_owner, newOwner);
    }

    // slither-disable-end missing-zero-check

    /// @notice Completes a two-step transfer. Only the pending owner can call it.
    function acceptOwnership() external {
        address pending = _pendingOwner;
        if (msg.sender != pending) revert Unauthorized(msg.sender);
        address previous = _owner;
        _owner = pending;
        delete _pendingOwner;
        emit OwnershipTransferred(previous, pending);
    }

    /// @notice Pauses or unpauses deposits. Withdrawals are unaffected.
    function setDepositsPaused(bool paused) external onlyOwner {
        _depositsPaused = paused;
        emit DepositsPausedSet(paused);
    }

    /// @notice The deposited balance of `account`, in wei.
    function balanceOf(address account) external view returns (uint256) {
        return _balances[account];
    }

    /// @notice The sum of all deposited balances, in wei.
    function totalDeposits() external view returns (uint256) {
        return _totalDeposits;
    }

    /// @notice The current owner; `address(0)` until the first pending owner accepts.
    function owner() external view returns (address) {
        return _owner;
    }

    /// @notice The nominated owner, or `address(0)` when no transfer is pending.
    function pendingOwner() external view returns (address) {
        return _pendingOwner;
    }

    /// @notice Whether deposits are paused.
    function depositsPaused() external view returns (bool) {
        return _depositsPaused;
    }

    function _checkOwner() private view {
        if (msg.sender != _owner) revert Unauthorized(msg.sender);
    }
}
