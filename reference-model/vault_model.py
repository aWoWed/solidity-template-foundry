"""Reference model of SampleVault for differential fuzzing (test/diff/SampleVaultDiff.t.sol).

Usage: vault_model.py <0x-hex of abi.encode(Op[])>, where Op = (uint8 kind, uint8 actor, uint256 amount, bool flag)
and kind is 0 = deposit, 1 = withdraw, 2 = owner sets the pause flag, 3 = actor sets the pause flag.

Replays the operations with Python integers and the vault's revert rules, then prints the hex of
abi.encode(uint256[3] balances, uint256 totalDeposits, bool[] ok) to stdout, which is all the ffi call reads.
Standard library only. Errors go to stderr with exit code 1.
"""

import sys

WORD = 32
ACTORS = 3
DEPOSIT, WITHDRAW, OWNER_PAUSE, ACTOR_PAUSE = range(4)


def words(data: bytes) -> list[int]:
    if len(data) % WORD:
        raise ValueError(f"input is {len(data)} bytes, not a whole number of words")
    return [int.from_bytes(data[i : i + WORD], "big") for i in range(0, len(data), WORD)]


def decode_ops(data: bytes) -> list[tuple[int, int, int, bool]]:
    w = words(data)
    offset = w[0] // WORD
    count = w[offset]
    body = w[offset + 1 :]
    if len(body) < 4 * count:
        raise ValueError(f"expected {count} ops, got {len(body) // 4}")
    ops = []
    for k in range(count):
        kind, actor, amount, flag = body[4 * k : 4 * k + 4]
        if kind > ACTOR_PAUSE or actor >= ACTORS or flag > 1:
            raise ValueError(f"op {k} is malformed: {(kind, actor, amount, flag)}")
        ops.append((kind, actor, amount, bool(flag)))
    return ops


def replay(ops):
    balances = [0] * ACTORS
    total = 0
    paused = False
    oks = []
    for kind, actor, amount, flag in ops:
        if kind == DEPOSIT:
            ok = not paused and amount > 0
            if ok:
                balances[actor] += amount
                total += amount
        elif kind == WITHDRAW:
            # Withdrawals never depend on the pause flag.
            ok = 0 < amount <= balances[actor]
            if ok:
                balances[actor] -= amount
                total -= amount
        elif kind == OWNER_PAUSE:
            ok = True
            paused = flag
        else:
            ok = False  # only the owner may set the pause flag
        oks.append(ok)
    return balances, total, oks


def encode_result(balances, total, oks) -> bytes:
    head = [*balances, total, (ACTORS + 2) * WORD]
    tail = [len(oks), *(int(ok) for ok in oks)]
    return b"".join(v.to_bytes(WORD, "big") for v in head + tail)


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print(__doc__, file=sys.stderr)
        return 1
    arg = argv[1]
    try:
        data = bytes.fromhex(arg[2:] if arg.startswith("0x") else arg)
        result = encode_result(*replay(decode_ops(data)))
    except ValueError as e:
        print(f"vault_model: {e}", file=sys.stderr)
        return 1
    sys.stdout.write("0x" + result.hex())
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
