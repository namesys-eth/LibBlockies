#!/usr/bin/env python3
"""Statistical analysis of Blockies pixel-tone distribution.

The Solidity renderer draws three HSL colors in a fixed order:
    1st -> tone 1
    2nd -> tone 0
    3rd -> tone 2

A pixel's tone is `((rand * 23) / 2**31) / 10`, i.e. in {0, 1, 2}. Only the
left half (4 columns x 8 rows = 32 cells) is emitted; the right half is an SVG
mirror. A tone of 0 is the background, so the number of emitted subpaths (and
thus bytes) is the number of non-background cells — the background tone choice
directly controls gas.

Addresses are generated as a hash chain (`addr[i+1] = H(addr[i])`) rather than
from a language PRNG, so the sample mirrors the way an on-chain caller is likely
to enumerate identicons. (SHA3-256 stands in for keccak256; both are good mixing
functions and the blockies seed only sees the address bytes.)

Reports:
  - average cells per tone (and per draw-order color slot);
  - which tone is most often the largest;
  - expected cell count for each candidate background strategy.

Usage:
    python3 test/blockies_stats.py [N]
"""

import hashlib
import sys
from collections import Counter

MASK32 = 0xFFFFFFFF


def to_int32(x: int) -> int:
    x &= MASK32
    return x - (1 << 32) if x & 0x80000000 else x


def seedrand(seed: bytes) -> list[int]:
    s = [0, 0, 0, 0]
    for i, v in enumerate(seed):
        j = i & 3
        s[j] = to_int32(((s[j] << 5) - s[j]) + v)
    return s


def rand(s: list[int]) -> int:
    t = to_int32(s[0] ^ (s[0] << 11))
    s[0], s[1], s[2] = s[1], s[2], s[3]
    s[3] = to_int32(s[3] ^ (s[3] >> 19) ^ t ^ (t >> 8))
    return s[3] & MASK32


def left_half_tones(addr: int) -> list[int]:
    s = seedrand(b"0x%040x" % addr)
    for _ in range(3):  # three colors, 6 draws each
        for _ in range(6):
            rand(s)
    tones = []
    for _ in range(8):  # rows
        for _ in range(4):  # cols (left half)
            tones.append((rand(s) * 23) // (1 << 31) // 10)
    return tones


def hash_chain(n: int, seed: bytes = b"blockies"):
    a = hashlib.sha3_256(seed).digest()[:20]
    for _ in range(n):
        yield int.from_bytes(a, "big")
        a = hashlib.sha3_256(a).digest()[:20]


def simulate(n: int):
    tone_sum = [0, 0, 0]
    tone_max_wins = [0, 0, 0]
    cells_if_bg = [0, 0, 0]
    cells_swap = 0
    worst = 0
    for addr in hash_chain(n):
        counts = Counter(left_half_tones(addr))
        c = [counts.get(t, 0) for t in range(3)]
        for t in range(3):
            tone_sum[t] += c[t]
            cells_if_bg[t] += 32 - c[t]
        mx = max(range(3), key=lambda t: c[t])
        tone_max_wins[mx] += 1
        # Counterfactual: background = the more common of tone 0 / tone 1 (tie -> tone 0).
        bg = 1 if c[1] > c[0] else 0
        cells = 32 - c[bg]
        cells_swap += cells
        worst = max(worst, cells)
    return tone_sum, tone_max_wins, cells_if_bg, cells_swap, worst


def main() -> None:
    n = int(sys.argv[1]) if len(sys.argv) > 1 else 200_000
    tone_sum, wins, cells_if_bg, cells_swap, worst = simulate(n)

    def avg(x):
        return x / n

    print(f"addresses analysed: {n} (hash chain, sha3-256 stand-in for keccak256)")
    print("left-half pixels per address: 32\n")

    print("average boxes per tone (tone -> draw-order color slot):")
    print(f"  tone 0 (2nd color) : {avg(tone_sum[0]):.3f}")
    print(f"  tone 1 (1st color) : {avg(tone_sum[1]):.3f}")
    print(f"  tone 2 (3rd color) : {avg(tone_sum[2]):.3f}")
    print()

    print("largest tone frequency:")
    for t in range(3):
        print(f"  tone {t}: {100 * wins[t] / n:.2f}%")
    print()

    print("expected non-background cells (emitted subpaths) per background strategy:")
    for t in range(3):
        print(f"  fixed background = tone {t}: {avg(cells_if_bg[t]):.3f}")
    print(f"  per-address swap (reverted): {avg(cells_swap):.3f}   worst-case: {worst}")
    print()
    print(
        "Design: tone 0 and tone 1 are statistically tied, tone 2 is rare; the shipped renderer "
        "always uses tone 0 (2nd PRNG color) as the background. The per-address swap above would "
        f"save {100 * (1 - cells_swap / cells_if_bg[0]):.1f}% of cells but costs more gas (extra pass); "
        "it was measured and reverted."
    )


if __name__ == "__main__":
    main()
