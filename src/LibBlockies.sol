// SPDX-License-Identifier: WTFPL.ETH
pragma solidity ^0.8.30;

/**
 * @title LibBlockies
 * @notice Generates deterministic identicon SVG graphics from Ethereum addresses.
 * @dev Port of wighawag/blockies-nft (https://github.com/wighawag/blockies-nft), serialized
 *      compactly (cf. bpierre/blo) with half+mirror: each left-half cell becomes a minimal
 *      unit-square subpath `Mx,y h1 v1 h-1` (11 bytes; fill auto-closes), grouped per color and
 *      mirrored once with a transform. Squares and HSL colors are written straight into
 *      preallocated buffers in assembly; only the final document goes through `string.concat`.
 *
 *      Self-contained: `generate` returns a complete `<svg>...</svg>` document.
 */
library LibBlockies {
    /// @dev `M0,0h1v1h-1` (11 bytes); `_appendSquare` patches x and y at offsets 1 and 3.
    uint256 private constant SQUARE_TEMPLATE = 0x4d302c3068317631682d31000000000000000000000000000000000000000000;

    /// @dev One buffer per color path: 32 left-half cells * 11 bytes = 352; the last template
    ///      `mstore` starts at offset 341 and touches up to byte 373 < 384 (32-byte aligned).
    uint256 private constant GROUP_CAPACITY = 384;

    /**
     * @dev Initializes PRNG state from an address, folding the 42 seed bytes (`"0x"` + 40
     *      lowercase hex chars) into the lanes directly: seed byte `i` mixes into lane
     *      `i mod 4` as `s = s * 31 + char`. The final `and` makes the per-step `int32`
     *      truncation a no-op, so no `signextend` is needed while accumulating.
     * @param who Address to seed from
     * @return packed Four int32 lanes packed into bytes32
     */
    function _seedrand(address who) internal pure returns (bytes32 packed) {
        assembly ("memory-safe") {
            /// @dev ASCII char for hex nibble `x`: `'0'+x` for 0-9, `'a'+x-10` for a-f.
            function nib(x) -> c {
                c := add(add(48, x), mul(gt(x, 9), 39))
            }
            let s0 := 48 // '0'
            let s1 := 120 // 'x'
            let s2 := nib(shr(156, who))
            let s3 := nib(and(shr(152, who), 0xf))
            for { let sh := 148 } gt(sh, 4) { sh := sub(sh, 16) } {
                s0 := add(mul(s0, 31), nib(and(shr(sh, who), 0xf)))
                s1 := add(mul(s1, 31), nib(and(shr(sub(sh, 4), who), 0xf)))
                s2 := add(mul(s2, 31), nib(and(shr(sub(sh, 8), who), 0xf)))
                s3 := add(mul(s3, 31), nib(and(shr(sub(sh, 12), who), 0xf)))
            }
            s0 := add(mul(s0, 31), nib(and(shr(4, who), 0xf)))
            s1 := add(mul(s1, 31), nib(and(who, 0xf)))
            packed := or(
                or(and(s0, 0xffffffff), shl(32, and(s1, 0xffffffff))),
                or(shl(64, and(s2, 0xffffffff)), shl(96, and(s3, 0xffffffff)))
            )
        }
    }

    /**
     * @dev Xorshift128 PRNG step
     * @param packed Current PRNG state
     * @return r Random uint256 value
     * @return s Next PRNG state
     */
    function _rand(bytes32 packed) internal pure returns (uint256 r, bytes32 s) {
        assembly ("memory-safe") {
            // `signextend(3, ...)` pulls each lane out as a signed int32; bit 31 of the draw
            // cancels (`s3' = s3^(s3>>19)^t^(t>>8)` has bit31 = s3_31^t_31^s3_31^t_31 = 0),
            // so `r` needs no mask and always lies in [0, 2^31).
            let t := signextend(3, xor(packed, shl(11, packed)))
            let s3 := signextend(3, shr(96, packed))
            r := xor(xor(s3, sar(19, s3)), xor(t, sar(8, t)))
            s := or(shr(32, packed), shl(96, r))
        }
    }

    /**
     * @dev Draws one `hsl(H,S%,L%)` color (H 0..359, S 40..99, L 0..99; no leading zeros),
     *      written straight into a fresh buffer — at most 16 bytes.
     * @param seed Current PRNG state
     * @return _out HSL color string (e.g., "hsl(180,50%,25%)")
     * @return s Next PRNG state
     */
    function _setColor(bytes32 seed) internal pure returns (string memory _out, bytes32 s) {
        unchecked {
            uint256 r;
            (r, s) = _rand(seed);
            uint256 hue = (r * 360) / 2147483648;
            (r, s) = _rand(s);
            uint256 saturation = (r * 60) / 2147483648 + 40;
            uint256 acc;
            (r, s) = _rand(s);
            acc = r;
            (r, s) = _rand(s);
            acc += r;
            (r, s) = _rand(s);
            acc += r;
            (r, s) = _rand(s);
            uint256 light = ((acc + r) * 25) / 2147483648;
            assembly ("memory-safe") {
                // Writes `n` (<1000) as decimal digits at `c`; returns the next cursor.
                function dec(c, n) -> nc {
                    switch lt(n, 10)
                    case 1 {
                        mstore8(c, add(48, n))
                        nc := add(c, 1)
                    }
                    default {
                        let hi := div(n, 10)
                        if iszero(lt(n, 100)) {
                            mstore8(c, add(48, div(hi, 10)))
                            hi := mod(hi, 10)
                            c := add(c, 1)
                        }
                        mstore8(c, add(48, hi))
                        mstore8(add(c, 1), add(48, mod(n, 10)))
                        nc := add(c, 2)
                    }
                }
                _out := mload(0x40)
                mstore(0x40, add(_out, 0x60)) // length word + 64-byte scratch (word writes overshoot)
                let c := add(_out, 0x20)
                mstore(c, shl(224, 0x68736c28)) // "hsl("
                c := dec(add(c, 4), hue)
                mstore8(c, 0x2c) // ","
                c := dec(add(c, 1), saturation)
                mstore(c, shl(240, 0x252c)) // "%,"
                c := dec(add(c, 2), light)
                mstore(c, shl(240, 0x2529)) // "%)"
                mstore(_out, sub(add(c, 2), add(_out, 0x20)))
            }
        }
    }

    /**
     * @dev Appends `Mx,yh1v1h-1` (exactly 11 bytes) into a buffer. `x` in 0..3, `y` in 0..7.
     * @param buf Destination buffer (capacity must exceed `off + 11`).
     * @param off Current write offset within `buf`.
     * @param x Cell column (0..3).
     * @param y Cell row (0..7).
     * @return noff Offset after the appended subpath.
     */
    function _appendSquare(bytes memory buf, uint256 off, uint256 x, uint256 y) private pure returns (uint256 noff) {
        assembly ("memory-safe") {
            let p := add(add(buf, 0x20), off)
            mstore(p, SQUARE_TEMPLATE)
            mstore8(add(p, 1), add(48, x))
            mstore8(add(p, 3), add(48, y))
            noff := add(off, 11)
        }
    }

    /// @dev Draws the palette (main, background, spot) and each color's left-half square
    ///      buffer — the parts `generate`/`generateFragment` assemble with one `string.concat`.
    function _parts(address who)
        private
        pure
        returns (
            string memory bg,
            string memory color1,
            string memory color2,
            string memory colorSquares,
            string memory spotSquares
        )
    {
        bytes32 s = _seedrand(who);

        (color1, s) = _setColor(s);
        (bg, s) = _setColor(s);
        (color2, s) = _setColor(s);

        bytes memory cbuf;
        bytes memory sbuf;
        assembly ("memory-safe") {
            cbuf := mload(0x40)
            sbuf := add(cbuf, add(0x20, GROUP_CAPACITY))
            mstore(0x40, add(sbuf, add(0x20, GROUP_CAPACITY)))
        }
        uint256 lenColor = 0;
        uint256 lenSpot = 0;

        uint256 r;
        unchecked {
            // Tone `p = (r * 23 / 2^31) / 10` on `r < 2^31` (see `_rand`) is 0, 1 or 2 —
            // checked directly as thresholds on `r * 23 < 23 * 2^31`.
            for (uint256 y = 0; y < 8; y++) {
                (r, s) = _rand(s);
                uint256 v0 = r * 23;
                (r, s) = _rand(s);
                uint256 v1 = r * 23;
                (r, s) = _rand(s);
                uint256 v2 = r * 23;
                (r, s) = _rand(s);
                uint256 v3 = r * 23;

                if (v0 >= 21474836480) {
                    if (v0 < 42949672960) lenColor = _appendSquare(cbuf, lenColor, 0, y);
                    else lenSpot = _appendSquare(sbuf, lenSpot, 0, y);
                }
                if (v1 >= 21474836480) {
                    if (v1 < 42949672960) lenColor = _appendSquare(cbuf, lenColor, 1, y);
                    else lenSpot = _appendSquare(sbuf, lenSpot, 1, y);
                }
                if (v2 >= 21474836480) {
                    if (v2 < 42949672960) lenColor = _appendSquare(cbuf, lenColor, 2, y);
                    else lenSpot = _appendSquare(sbuf, lenSpot, 2, y);
                }
                if (v3 >= 21474836480) {
                    if (v3 < 42949672960) lenColor = _appendSquare(cbuf, lenColor, 3, y);
                    else lenSpot = _appendSquare(sbuf, lenSpot, 3, y);
                }
            }
        }

        assembly ("memory-safe") {
            mstore(cbuf, lenColor)
            mstore(sbuf, lenSpot)
            colorSquares := cbuf // shared bytes/string layout: reinterpret, no copy
            spotSquares := sbuf
        }
    }

    /**
     * @notice Generates a Blockies identicon as a mirror-symmetric SVG fragment
     * @dev Same drawing as `generate` without the `<svg>` wrapper and background path; the
     *      background color is returned so callers can compose their own document. Tone-0
     *      cells are transparent and reveal whatever sits underneath.
     * @param who The Ethereum address to generate the identicon for
     * @return fragment `<g id="k">` group (left-half paths) plus the mirror `<use>`
     * @return bgColor Background HSL color string (e.g. "hsl(180,50%,25%)")
     */
    function generateFragment(address who) internal pure returns (string memory fragment, string memory bgColor) {
        string memory color1;
        string memory color2;
        string memory colorSquares;
        string memory spotSquares;
        (bgColor, color1, color2, colorSquares, spotSquares) = _parts(who);
        fragment = string.concat(
            '<g id="k"><path fill="',
            color1,
            '" d="',
            colorSquares,
            '"/><path fill="',
            color2,
            '" d="',
            spotSquares,
            '"/></g><use href="#k" transform="matrix(-1 0 0 1 8 0)"/>'
        );
    }

    /**
     * @notice Generates a complete, self-contained Blockies identicon SVG document
     * @param who The Ethereum address to generate the identicon for
     * @return svg Full `<svg>` document with a square background and mirrored identicon
     */
    function generate(address who) internal pure returns (string memory svg) {
        (
            string memory bgColor,
            string memory color1,
            string memory color2,
            string memory colorSquares,
            string memory spotSquares
        ) = _parts(who);
        svg = string.concat(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8" shape-rendering="optimizeSpeed"><path fill="',
            bgColor,
            '" d="M0,0H8V8H0z"/><g id="k"><path fill="',
            color1,
            '" d="',
            colorSquares,
            '"/><path fill="',
            color2,
            '" d="',
            spotSquares,
            '"/></g><use href="#k" transform="matrix(-1 0 0 1 8 0)"/></svg>'
        );
    }
}
