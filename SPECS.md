# LibBlockies — Specification

Status: implemented · Sources: `src/LibBlockies.sol`, `ts/blockies.ts`

## 1. Summary

`LibBlockies` deterministically converts an Ethereum address into an identicon rendered as a
complete, self-contained SVG document. Port of
[wighawag/blockies-nft](https://github.com/wighawag/blockies-nft) implementing the
[ethereum/blockies](https://github.com/ethereum/blockies) algorithm; blockies-only (no metadata
layer). Serialization follows [bpierre/blo](https://github.com/bpierre/blo)'s 8×8 unit-square
geometry, rendered as a 4×8 left half mirrored horizontally.

## 2. Interface

```solidity
library LibBlockies {
    /// Full `<svg>...</svg>` document with a square background and mirrored identicon.
    function generate(address who) internal pure returns (string memory svg);

    /// Fragment (`<g id="k">` + mirror `<use>`) and the background color.
    function generateFragment(address who) internal pure returns (string memory fragment, string memory bgColor);
}
```

Both are `internal pure`, inlined into the caller, and write no state; they share `_parts`
(palette + square buffers) and each do one `string.concat`. The TS port exposes `svg(who,
size?)`, `dataUri(who, size?)`, and the canonical `renderData(who)`.

## 3. Algorithm

1. **Seed** (`_seedrand`): folds the 42 seed bytes (`"0x"` + the 40 lowercase hex nibbles of
   `who`) into the lanes directly in assembly — no hex string is materialized. Byte `v` at
   index `i` mixes into lane `s[i mod 4] = int32(s[i mod 4] * 31 + v)`; the int32 truncation
   is deferred to the final lane mask.
2. **PRNG** (`_rand`): xorshift128 on four signed int32 lanes — `t = s0 ^ (s0 << 11)`;
   `(s0, s1, s2) = (s1, s2, s3)`; `s3 = s3 ^ (s3 >> 19) ^ t ^ (t >> 8)`; draw `r = s3 & 0xffffffff`
   (bit 31 of `s3` self-cancels, so `r < 2^31`).
3. **Colors** (`_setColor`, three draws in order main, background, spot):
   `hue = r * 360 / 2^31` (0..359), `sat = r * 60 / 2^31 + 40` (40..99),
   `light = (r1 + r2 + r3 + r4) * 25 / 2^31` (0..99) → `hsl(H,S%,L%)`, no leading zeros.
4. **Cells**: for each of 8 rows, four left-half draws give tone `p = (r * 23 / 2^31) / 10`
   ∈ {0, 1, 2} — checked as thresholds on `r * 23` (`< 10·2^31` background, `< 20·2^31` color,
   else spot); `0` is transparent (reveals background).
5. **Serialization**: each tone-1/2 cell appends `Mx,yh1v1h-1` (x ∈ 0..3, y ∈ 0..7; 11 B; fill
   auto-closes) to its group buffer; the group is mirrored once.

## 4. Output grammar

```
svg      = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8" shape-rendering="optimizeSpeed">'
           '<path fill="' hsl '" d="M0,0H8V8H0z"/>' fragment '</svg>'
fragment = '<g id="k"><path fill="' hsl '" d="' squares '"/><path fill="' hsl '" d="' squares '"/></g>'
           '<use href="#k" transform="matrix(-1 0 0 1 8 0)"/>'
hsl      = 'hsl(' DIGIT{1,3} ',' DIGIT{2} '%,' DIGIT{1,2} '%)'
squares  = { 'M' x ',' y 'h1v1h-1' }     // x ∈ 0..3, y ∈ 0..7; 11 bytes each
```

No `<defs>`, JSON, `data:` prefix, or external resources. The TS port emits the same markup
plus `width`/`height` attributes.

## 5. Invariants

- `generate(x)` is deterministic; distinct addresses differ with overwhelming probability.
- Output starts with `<svg` and ends with `</svg>`; every `d` attribute is a multiple of 11 B.
- `generate` equals the `<svg>` wrapper + background path + `generateFragment`'s fragment, and
  its embedded background equals `generateFragment`'s `bgColor`.
- The zero address is valid and stable (pinned hash in tests); `address(1)` exercises an empty
  spot group (`d=""`).

## 6. Dependencies

- `src/LibBlockies.sol` has zero external dependencies.
- `solady/utils/LibString.sol` (`v0.1.26`) — tests and baselines only (`toHexString`, string utils).
- `blo` `2.1.1` (TS devDependency) — cross-checks `renderData` in tests.
- Build: `solc 0.8.34`, `optimizer = true, runs = 200` (documented gas assumes it).

## 7. Non-goals

- Metadata / proquint names, color or pixel customization, explicit right-half columns (columns 4–7).
