# AGENTS.md

Guidance for agents working in this repository.

## Project

`LibBlockies` is a Foundry project: a single-purpose Solidity library that renders deterministic
Ethereum-address identicons as complete SVG documents, plus a byte-matching TypeScript port
(Node type-stripping, no build step). Port of
[wighawag/blockies-nft](https://github.com/wighawag/blockies-nft); compact 4×8 + mirror
markup (`viewBox="0 0 8 8"`) cf. [bpierre/blo](https://github.com/bpierre/blo).

- `src/LibBlockies.sol` returns a full `<svg>`; no metadata layer.
- `generate`/`generateFragment` are `internal pure`, inlined, and share `_parts` (palette +
  square buffers); each does exactly one `string.concat`.
- Output: 8×8 `viewBox`, each left-half cell an 11-byte unit-square subpath, one mirror
  `matrix(-1 0 0 1 8 0)`.

## Commands

```shell
forge fmt --check && forge build --sizes && forge test   # Solidity
(cd ts && npm ci && npm test)                          # TS port: node --test *.test.ts
python3 test/blockies_stats.py 200000                  # tone-distribution analysis
```

Definition of done: `forge fmt --check && forge build --sizes && forge test && (cd ts && npm ci && npm test)`.

## Layout

```
src/LibBlockies.sol                  # the library (only production contract)
ts/blockies.ts, blockies.test.ts     # TS port + node:test tests (artifacts + `blo` cross-check)
test/LibBlockies.t.sol               # correctness, well-formedness, memory safety
test/LibBlockiesCross.t.sol          # per-cell colors vs upstream/concat + gas comparison
test/LibBlockiesArtifacts.t.sol      # writes test/data/*.svg
test/LibBlockiesHarness.sol          # external call boundary for gas measurement
test/SvgCells.sol                    # shared SVG -> per-cell color parsers
test/reference/                      # upstream + concat baselines (NOT production)
test/data/                           # generated SVG artifacts (read-write fs permission)
test/blockies_stats.py               # tone-distribution analysis
SPECS.md                             # specification
lib/                                 # forge-std, solady (submodules)
```

## Conventions

- Solidity `^0.8.30`, `solc 0.8.34`, 4-space indent, `forge fmt` authoritative.
- `src/LibBlockies.sol` has zero external dependencies; keep it that way (`solady` is for
  tests/baselines).
- Bounded hot-path arithmetic is `unchecked`; do not remove it or add checked math.
- Keep the hot path lean: colors (`_setColor`), squares (`_appendSquare`), and `_parts` buffers
  are assembly; helper calls add a frame each (a "clever" single-buffer rewrite was ~1.7x worse).
- Keep `_appendSquare`'s 11-byte template/patches and `GROUP_CAPACITY` (384 ≥ byte 373) in
  sync; do not add a per-cell mirror or `<defs>`.
- TS: erasable syntax only (Node ≥22.18 strips types); imports use `.ts` extensions.

## Dependencies / baselines

- `src/LibBlockies.sol` — zero external dependencies.
- `lib/solady` @ `v0.1.26` — `LibString`, tests/baselines only.
- `blo` `2.1.1` — TS devDependency; `bloImage` cross-checks `renderData` in tests.
- `test/reference/` — upstream renderer (vendored from
  [wighawag/blockies-nft](https://github.com/wighawag/blockies-nft)) + concat `<use>`/1000-grid
  baseline. Only per-cell colors are compared across baselines
  (`test/LibBlockiesCross.t.sol`, `SvgCells`).

## Notes

- Never assert exact gas; assert relative ordering only (numbers drift with compiler version).
- `test/LibBlockiesCross.t.sol` is the strongest check: it parses our SVG and the upstream/concat
  SVG into per-cell color maps (`SvgCells`) and asserts equality, plus fuzz-checks gas.
- `ts/blockies.test.ts` cross-checks the TS data against the `test/data` artifacts — refresh
  them with `forge test --match-path test/LibBlockiesArtifacts.t.sol` before running.
