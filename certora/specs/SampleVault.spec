// SampleVault starter spec, DELETE-ME together with the vault
// Run: npm run certora (needs CERTORAKEY, runs in the certora target of the tool image)
// optimistic_fallback: the withdraw payout is a plain ETH transfer that may fail. Without it, use a DISPATCHER summary

methods {
    function balanceOf(address) external returns (uint256) envfree;
    function totalDeposits() external returns (uint256) envfree;
    function owner() external returns (address) envfree;
    function pendingOwner() external returns (address) envfree;
    function depositsPaused() external returns (bool) envfree;
}

definition validCaller(env e) returns bool = e.msg.sender != 0 && e.msg.sender != currentContract;

ghost mathint sumOfBalances {
    init_state axiom sumOfBalances == 0;
}

hook Sstore _balances[KEY address account] uint256 newBalance (uint256 oldBalance) {
    sumOfBalances = sumOfBalances + newBalance - oldBalance;
}

hook Sload uint256 balance _balances[KEY address account] {
    require sumOfBalances >= to_mathint(balance);
}

// Set by withdraw's ETH transfer. Persistent, so they survive the revert a failed transfer causes
persistent ghost bool transferSeen;
persistent ghost bool transferOk;

hook CALL(uint g, address addr, uint value, uint argsOffset, uint argsLength, uint retOffset, uint retLength) uint rc {
    transferSeen = true;
    transferOk = rc != 0;
}

// totalDeposits is the sum of all balances
invariant totalEqualsSum()
    to_mathint(totalDeposits()) == sumOfBalances
    {
        preserved with (env e) {
            require validCaller(e);
        }
    }

// The vault holds at least what it owes. ">=" because ETH can be force-sent to any address
invariant solvency()
    to_mathint(nativeBalances[currentContract]) >= to_mathint(totalDeposits())
    {
        preserved with (env e) {
            require validCaller(e);
            require nativeBalances[currentContract] + e.msg.value <= max_uint256;
        }
    }

// A successful withdraw takes exactly amount off the balance and totalDeposits and pays it out in ETH
rule withdrawDecreasesExactly(uint256 amount) {
    env e;
    require validCaller(e);
    require nativeBalances[e.msg.sender] + amount <= max_uint256;

    mathint balanceBefore = balanceOf(e.msg.sender);
    mathint totalBefore = totalDeposits();
    mathint ethBefore = nativeBalances[e.msg.sender];

    withdraw(e, amount);

    assert to_mathint(balanceOf(e.msg.sender)) == balanceBefore - amount;
    assert to_mathint(totalDeposits()) == totalBefore - amount;
    assert to_mathint(nativeBalances[e.msg.sender]) == ethBefore + amount;
}

// Only the owner flips the pause flag, and only through setDepositsPaused
rule onlyOwnerChangesPause(method f) filtered { f -> !f.isView } {
    env e;
    calldataarg args;
    bool pausedBefore = depositsPaused();
    address ownerBefore = owner();

    f(e, args);

    assert depositsPaused() != pausedBefore
        => e.msg.sender == ownerBefore && f.selector == sig:setDepositsPaused(bool).selector;
}

// Pausing never changes whether a withdraw succeeds. Both runs start from the same state and are
// pinned to the same transfer outcome, so the flag is the only difference
rule pauseDoesNotChangeWithdrawOutcome(uint256 amount) {
    env e;
    env eOwner;
    require eOwner.msg.sender == owner() && eOwner.msg.value == 0;
    storage initial = lastStorage;

    setDepositsPaused(eOwner, false);
    havoc transferSeen assuming transferSeen@new == false;
    withdraw@withrevert(e, amount);
    bool revertedUnpaused = lastReverted;
    bool seenUnpaused = transferSeen;
    bool okUnpaused = transferOk;

    setDepositsPaused(eOwner, true) at initial;
    havoc transferSeen assuming transferSeen@new == false;
    withdraw@withrevert(e, amount);
    bool revertedPaused = lastReverted;
    bool seenPaused = transferSeen;
    bool okPaused = transferOk;

    require seenUnpaused && seenPaused => okUnpaused == okPaused;
    assert revertedUnpaused == revertedPaused;
}
