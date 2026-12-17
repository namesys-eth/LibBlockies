// SPDX-License-Identifier: WTFPL.ETH
//
// The TS renderer must agree with the Solidity renderer on the identicon *data* (palette +
// 32-cell tone grid). We parse the Solidity-generated artifacts in ../test/data to prove it,
// independently of the two (intentionally different) SVG serializations, and cross-check the
// canonical data against the `blo` package (bpierre/blo) — see the mapping comment below.

import test from "node:test";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

import { bloImage } from "blo";
import { dataUri, renderData, svg } from "./blockies.ts";

const here = dirname(fileURLToPath(import.meta.url));
const dataDir = join(here, "..", "test", "data");

const CASES: Record<string, `0x${string}`> = {
  vitalik: "0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045",
  deposit: "0x00000000219ab540356cBB839Cbe05303d7705Fa",
  dead: "0x000000000000000000000000000000000000dEaD",
  zero: "0x0000000000000000000000000000000000000000",
};

// --- parse our Solidity SVG into canonical { palette, data } -------------------------------

function parseHsl(str: string): [number, number, number] | null {
  const m = /hsl\((\d+),(\d+)%,(\d+)%\)/.exec(str);
  return m ? [Number(m[1]), Number(m[2]), Number(m[3])] : null;
}

function attr(str: string, prefix: string): string {
  const start = str.indexOf(prefix) + prefix.length;
  return str.slice(start, str.indexOf('"', start));
}

function applyLeft(d: string, data: Uint8Array, color: number): void {
  for (const m of d.matchAll(/M(\d),(\d)/g)) {
    data[Number(m[2]) * 4 + Number(m[1])] = color;
  }
}

// Production SVG: `<path fill=bg d="M0,0H8V8H0z"/>` + `<g id="k">` with two unit-square paths
// (left cells only, x 0..3) + a mirror. We recover the 32 left-half tones from the paths.
function parseSolidity(markup: string) {
  const parts = markup.split("<path"); // [prefix, bg, color, spot]
  const bg = parseHsl(parts[1]);
  const color = parseHsl(parts[2]);
  const spot = parseHsl(parts[3]);
  const data = new Uint8Array(32);
  applyLeft(attr(parts[2], 'd="'), data, 1);
  applyLeft(attr(parts[3], 'd="'), data, 2);
  return { palette: [bg, color, spot], data };
}

function readArtifact(name: string): string {
  return readFileSync(join(dataDir, `${name}.optimized.svg`), "utf8");
}

// --- tests ---------------------------------------------------------------------------------

test("is deterministic", () => {
  assert.equal(svg(CASES.dead), svg(CASES.dead));
});

test("matches the Solidity algorithm (palette + tone grid) for all fixtures", () => {
  for (const [name, address] of Object.entries(CASES)) {
    const sol = parseSolidity(readArtifact(name));
    const js = renderData(address);
    assert.deepEqual(js.palette, sol.palette, `palette mismatch for ${name}`);
    assert.deepEqual([...js.data], [...sol.data], `tone grid mismatch for ${name}`);
  }
});

// `bloImage(address)` returns `[data, palette]` in the same canonical layout as `renderData`:
// `data` is a Uint8Array(32) of left-half tones (index `row * 4 + col`; 0 = bg, 1 = color,
// 2 = spot) and `palette` is `[background, color, spot]` — the HSL triples just come back as
// `Uint16Array(3)` instead of plain numbers.
test("renderData matches the blo package for the fixtures and 1000 addresses", () => {
  const addresses: `0x${string}`[] = [
    ...Object.values(CASES),
    ...Array.from({ length: 1000 }, (_, i) => `0x${i.toString(16).padStart(40, "0")}` as `0x${string}`),
  ];
  for (const address of addresses) {
    const [bData, bPalette] = bloImage(address);
    const ours = renderData(address);
    assert.deepEqual([...ours.data], [...bData], `tone grid mismatch for ${address}`);
    ours.palette.forEach((hsl, i) => {
      assert.deepEqual(hsl, [...bPalette[i]], `palette[${i}] mismatch for ${address}`);
    });
  }
});

test("emits a compact 8x8 SVG with explicit size and a single mirror", () => {
  const out = svg(CASES.dead, 24);
  assert.ok(out.startsWith("<svg "));
  assert.ok(out.includes('viewBox="0 0 8 8"'));
  assert.ok(out.includes('width="24" height="24"'));
  assert.ok(out.includes('shape-rendering="optimizeSpeed"'));
  assert.ok(!out.includes("<defs>"), "no defs");
  assert.ok(out.includes('<g id="k">'));
  assert.ok(out.includes('<use href="#k" transform="matrix(-1 0 0 1 8 0)"/>'), "single mirror");
  assert.equal((out.match(/<path /g) || []).length, 3, "one path per palette color");
  assert.equal((out.match(/<\/svg>/g) || []).length, 1);
});

test("dataUri returns a decodable base64 SVG data URI", () => {
  const uri = dataUri(CASES.dead);
  assert.ok(uri.startsWith("data:image/svg+xml;base64,"));
  const decoded = Buffer.from(uri.split(",")[1], "base64").toString("binary");
  assert.equal(decoded, svg(CASES.dead));
});

test("accepts bigint input", () => {
  assert.equal(svg(BigInt(CASES.dead)), svg(CASES.dead));
});
