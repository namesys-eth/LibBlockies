# LibBlockies

Deterministic Ethereum-address identicons as compact SVG documents — a gas-optimized Solidity
library plus a byte-matching TypeScript port. See [`SPECS.md`](SPECS.md) for the algorithm and
output grammar.

## Examples

Written by the tests into `test/data/`:

| `vitalik.eth` | Eth2 Deposit | `0x…dEaD` | `0x0` |
|:-------------:|:------------:|:---------:|:-----:|
| <img src="test/data/vitalik.optimized.svg" width="96" height="96" alt="vitalik"> | <img src="test/data/deposit.optimized.svg" width="96" height="96" alt="deposit"> | <img src="test/data/dead.optimized.svg" width="96" height="96" alt="dead"> | <img src="test/data/zero.optimized.svg" width="96" height="96" alt="zero"> |

## Usage

```solidity
import {LibBlockies} from "./LibBlockies.sol";

string memory svg = LibBlockies.generate(0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045);
```

```ts
import { svg, dataUri } from "./ts/blockies.ts";

const markup = svg("0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045");   // 64px SVG
img.src = dataUri("0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045");    // base64 data URI
```

## Comparison

### Solidity

Shared harness boundary (Solc 0.8.34, `optimizer = true`, `runs = 200`):

| Renderer | Single render | 3 addresses | Bytes | Deps |
|----------|--------------:|------------:|------:|------|
| `src/LibBlockies.sol` (4×8 + mirror) | **28,302** | **81,848** | **575** | zero |
| Concat baseline (1000-grid `<use>`) | 65,140 | 186,140 | 1,237 | — |
| Upstream `wighawag/blockies-nft` | 99,564 | 298,822 | 1,861* | — |

Bytes for `0x…dEaD` (varies with filled-cell count, 454–575 over the fixtures). \*Upstream
emits a `data:` URI; 1,861 is the decoded SVG document (1,902 raw).

### TypeScript

| | `ts/blockies.ts` | `blo@2.1.1` |
|---|---|---|
| Runtime deps | none | none |
| Build step | none (erasable TS, Node ≥22.18 type-stripping) | none (prebuilt) |
| API | `svg`, `dataUri`, `renderData` | `blo`, `bloImage`, `bloSvg` |
| Output | 4×8 + mirror SVG (`viewBox="0 0 8 8"`) + `width`/`height` | inline both-halves SVG / data URI |

TS `renderData` matches `bloImage` on tone grid + palette for 1,004 addresses, and the emitted
SVG is byte-equal to the Solidity artifacts in `test/data/` (modulo `width`/`height`).

## Test coverage

`src/LibBlockies.sol`: 100% lines / statements / branches / functions (`forge coverage`).
`ts/blockies.ts`: 100% lines / functions, 94.7% branches (`node --test --experimental-test-coverage`;
the uncovered branch is the `btoa` fallback for non-Node runtimes).

## Commands

```shell
forge fmt --check && forge build --sizes && forge test   # Solidity
(cd ts && npm ci && npm test)                          # TS port
python3 test/blockies_stats.py 200000                  # tone analysis
```

Definition of done: `forge fmt --check && forge build --sizes && forge test && (cd ts && npm ci && npm test)`.

## References & license

- [`SPECS.md`](SPECS.md) — algorithm, output grammar, invariants.
- Algorithm: [ethereum/blockies](https://github.com/ethereum/blockies); on-chain port:
  [wighawag/blockies-nft](https://github.com/wighawag/blockies-nft).
- Compact geometry: [bpierre/blo](https://github.com/bpierre/blo); test strings: [solady](https://github.com/Vectorized/solady)
  `LibString` (`src/LibBlockies.sol` itself has zero external dependencies).
- License: `WTFPL.ETH` — see the SPDX tag in `src/LibBlockies.sol`.
