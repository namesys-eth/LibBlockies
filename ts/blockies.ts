// SPDX-License-Identifier: WTFPL.ETH
//
// TypeScript port of `src/LibBlockies.sol`: same xorshift128 algorithm and 4x8 + mirror markup
// (`viewBox="0 0 8 8"`, cf. bpierre/blo), plus explicit `width`/`height` for browser use. `renderData()` returns the
// canonical palette + 32-cell tone grid the tests cross-check against the Solidity artifacts.

/** One `hsl(H,S%,L%)` color: hue 0..359, saturation 40..99, lightness 0..99. */
export type Hsl = [number, number, number];

/** Canonical identicon data: palette is `[background, color, spot]`; `data` holds the 32
 *  left-half tones (index `row * 4 + col`, `0` = background, `1` = color, `2` = spot). */
export interface RenderData {
  palette: [Hsl, Hsl, Hsl];
  data: Uint8Array;
}

/** Normalizes an address (string or bigint) to `0x` + 40 lowercase hex chars. */
export function normalizeAddress(who: string | bigint): string {
  const hex = typeof who === "bigint" ? who.toString(16) : who.toLowerCase().replace(/^0x/, "");
  return "0x" + hex.padStart(40, "0");
}

/** Seeds the four xorshift128 lanes from the address (interleaved hash*31 + char). */
export function randomState(who: string | bigint): number[] {
  const seed = normalizeAddress(who);
  const s = [0, 0, 0, 0];
  for (let i = 0; i < seed.length; i++) {
    const j = i & 3;
    s[j] = (Math.imul(s[j], 31) + seed.charCodeAt(i)) | 0;
  }
  return s;
}

/** One xorshift128 step; mutates `s` and returns a value in [0, 1). */
export function next(s: number[]): number {
  const t = s[0] ^ (s[0] << 11);
  const w = s[3];
  s[0] = s[1];
  s[1] = s[2];
  s[2] = w;
  // `>>> 0` matches Solidity's `and(s3, 0xffffffff)`; the value is always < 2^31.
  s[3] = w ^ (w >> 19) ^ t ^ (t >> 8);
  return (s[3] >>> 0) / 2147483648;
}

/** Draws one HSL color `[hue, saturation, lightness]` and advances the state. */
export function randomColor(s: number[]): Hsl {
  const h = (next(s) * 360) | 0; // 0-359
  const sat = (40 + next(s) * 60) | 0; // 40-99
  const l = ((next(s) + next(s) + next(s) + next(s)) * 25) | 0; // 0-99
  return [h, sat, l];
}

/** Draw order matters: main color, background, spot, then the 32 pixel tones. */
export function renderData(who: string | bigint): RenderData {
  const s = randomState(who);
  const color = randomColor(s);
  const background = randomColor(s);
  const spot = randomColor(s);
  const data = new Uint8Array(32);
  for (let i = 0; i < 32; i++) data[i] = (next(s) * 2.3) | 0;
  return { palette: [background, color, spot], data };
}

// Each left-half cell is a minimal unit-square subpath (fill auto-closes; 11 bytes).
const SQUARES = Array.from({ length: 32 }, (_, i) => `M${i & 3},${i >> 2}h1v1h-1`);

const hsl = ([h, s, l]: Hsl): string => `hsl(${h},${s}%,${l}%)`;

/** Renders a compact, self-contained SVG document (default 64px). */
export function svg(who: string | bigint, size = 64): string {
  const { palette, data } = renderData(who);
  let color = "";
  let spot = "";
  for (let i = 0; i < 32; i++) {
    if (data[i] === 1) color += SQUARES[i];
    else if (data[i] === 2) spot += SQUARES[i];
  }
  return (
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8" shape-rendering="optimizeSpeed" width="${size}" height="${size}">` +
    `<path fill="${hsl(palette[0])}" d="M0,0H8V8H0z"/>` +
    `<g id="k"><path fill="${hsl(palette[1])}" d="${color}"/>` +
    `<path fill="${hsl(palette[2])}" d="${spot}"/></g>` +
    `<use href="#k" transform="matrix(-1 0 0 1 8 0)"/></svg>`
  );
}

const toBase64 = (str: string): string =>
  typeof btoa === "function" ? btoa(str) : Buffer.from(str, "binary").toString("base64");

/** Same as `svg()` but returned as a base64 `data:` URI, ready for `<img src>`. */
export function dataUri(who: string | bigint, size = 64): string {
  return "data:image/svg+xml;base64," + toBase64(svg(who, size));
}
