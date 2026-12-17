// SPDX-License-Identifier: WTFPL.ETH
pragma solidity ^0.8.30;

import {Test} from "forge-std/Test.sol";
import {LibString} from "solady/utils/LibString.sol";
import {LibBlockiesHarness} from "./LibBlockiesHarness.sol";

contract LibBlockiesTest is Test {
    using LibString for string;

    LibBlockiesHarness internal harness;

    address internal constant ALICE = 0x000000000000000000000000000000000000dEaD;
    address internal constant BOB = 0x7e902C638db299307565062dC7cd0397431BCB11;
    address internal constant CAROL = 0x00000000219ab540356cBB839Cbe05303d7705Fa;
    address internal constant ZERO = address(0);
    address internal constant MAX = 0xFFfFfFffFFfffFFfFFfFFFFFffFFFffffFfFFFfF;
    /// @dev Renders with an empty spot path (`d=""`), pinned by test_EdgeAddresses.
    address internal constant EMPTY_SPOT = address(1);

    function setUp() public {
        harness = new LibBlockiesHarness();
    }

    function test_Deterministic() public view {
        assertEq(harness.render(ALICE), harness.render(ALICE), "same input must yield same svg");
        assertEq(harness.render(ZERO), harness.render(ZERO));
    }

    function test_DifferentAddressesDiffer() public view {
        assertNotEq(keccak256(bytes(harness.render(ALICE))), keccak256(bytes(harness.render(BOB))));
    }

    function test_ReturnsFullSvgDocument() public view {
        string memory svg = harness.render(ALICE);

        assertGt(bytes(svg).length, 0, "svg must not be empty");
        assertTrue(svg.startsWith('<svg xmlns="http://www.w3.org/2000/svg"'), "must open with svg tag");
        assertTrue(svg.endsWith("</svg>"), "must close svg tag");
        assertEq(svg.indexOf("</svg>", 5), bytes(svg).length - 6, "exactly one closing tag");
    }

    function test_ContainsBackgroundAndIdenticonParts() public view {
        string memory svg = harness.render(ALICE);

        assertTrue(svg.contains('viewBox="0 0 8 8"'), "8x8 viewBox");
        assertTrue(svg.contains('<path fill="hsl('), "background path");
        assertTrue(svg.contains('d="M0,0H8V8H0z"/>'), "background square");
        assertTrue(svg.contains('<g id="k">'), "identicon group");
        assertTrue(svg.contains('transform="matrix(-1 0 0 1 8 0)"'), "mirror transform");
        assertFalse(svg.contains("<defs>"), "no defs");
    }

    function test_BackgroundColorMatchesFragment() public view {
        (string memory fragment, string memory bgColor) = harness.renderFragment(ALICE);
        string memory svg = harness.render(ALICE);

        assertTrue(svg.contains(string.concat('fill="', bgColor, '" d="M0,0H8V8H0z"/>')));
        assertTrue(svg.contains(fragment));
    }

    function test_NoProquintOrMetadataLeak() public view {
        string memory svg = harness.render(ALICE);
        assertFalse(svg.contains("data:application/json"), "must be blockies-only svg");
        assertFalse(svg.contains("trait_type"), "metadata must be dropped");
    }

    function testFuzz_WellFormedSvg(address who) public view {
        _assertWellFormed(harness.render(who));
    }

    /// @dev `generate` must equal the `<svg>` wrapper + background path + `generateFragment`.
    function testFuzz_GenerateWrapsFragment(address who) public view {
        (string memory fragment, string memory bgColor) = harness.renderFragment(who);
        string memory expected = string.concat(
            '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 8 8" shape-rendering="optimizeSpeed"><path fill="',
            bgColor,
            '" d="M0,0H8V8H0z"/>',
            fragment,
            "</svg>"
        );
        assertEq(harness.render(who), expected);
    }

    /// @dev A fresh allocation after `generate` must not overlap the returned string —
    ///      catches a mis-bumped free memory pointer in the assembly writers.
    function testFuzz_MemoryIsNotCorrupted(address who) public view {
        string memory svg = harness.render(who);
        bytes memory probe = new bytes(64);
        uint256 svgEnd;
        uint256 probePtr;
        assembly ("memory-safe") {
            svgEnd := add(add(svg, 0x20), mload(svg))
            probePtr := probe
        }
        assertGe(probePtr, svgEnd, "fresh allocation overlaps returned svg");
    }

    function test_EdgeAddresses() public view {
        _assertWellFormed(harness.render(ZERO));
        _assertWellFormed(harness.render(MAX));
        _assertWellFormed(harness.render(EMPTY_SPOT));
        assertTrue(harness.render(EMPTY_SPOT).contains('d=""/></g><use'), "address(1) must render an empty spot group");
    }

    function test_ZeroAddressIsStable() public view {
        assertEq(
            keccak256(bytes(harness.render(ZERO))), 0xd04578dec9a49caa91a88e109b37939c1cf7c0d0dfbc35e963765ef0f17dd20f
        );
    }

    /// @dev Well-formed document: `<svg>...</svg>` wrapper, one `id="k"`, no rounded borders,
    ///      every `d="..."` a multiple of 11 bytes, and all three `hsl(H,S%,L%)` in range.
    function _assertWellFormed(string memory svg) internal pure {
        assertTrue(svg.startsWith("<svg"));
        assertTrue(svg.endsWith("</svg>"));
        assertTrue(svg.contains('id="k"'));
        assertFalse(svg.contains("rx="), "no rounded border");
        _assertPathLengths(svg);
        _assertHslRanges(svg);
    }

    /// @dev Each `d="..."` (background square + the two color groups) must be a multiple of the
    ///      11-byte `Mx,yh1v1h-1` unit; exactly 3 paths expected (empty groups allowed).
    function _assertPathLengths(string memory svg) internal pure {
        bytes memory b = bytes(svg);
        uint256 pos;
        uint256 found;
        while (true) {
            pos = _find(b, ' d="', pos); // leading space excludes `id="k"`
            if (pos == b.length) break;
            found++;
            uint256 end = pos + 4;
            while (b[end] != 0x22) end++; // closing '"'
            assertEq((end - pos - 4) % 11, 0, "d length not a multiple of 11");
            pos = end;
        }
        assertEq(found, 3, "expected 3 paths");
    }

    /// @dev All three `hsl(H,S%,L%)` values must be exactly `h<360, 40<=s<=99, l<=99` with no
    ///      stray characters between the digits and punctuation.
    function _assertHslRanges(string memory svg) internal pure {
        bytes memory b = bytes(svg);
        uint256 pos;
        for (uint256 k; k < 3; k++) {
            pos = _find(b, "hsl(", pos);
            assertNotEq(pos, b.length, "missing hsl(");
            uint256 i = pos + 4;
            uint256 h;
            uint256 sat;
            uint256 l;
            (h, i) = _num(b, i);
            assertTrue(b[i] == 0x2c, "hsl: expected ',' after hue");
            (sat, i) = _num(b, i + 1);
            assertTrue(b[i] == 0x25 && b[i + 1] == 0x2c, "hsl: expected '%,' after saturation");
            (l, i) = _num(b, i + 2);
            assertTrue(b[i] == 0x25 && b[i + 1] == 0x29, "hsl: expected '%)' after lightness");
            assertLt(h, 360, "hue out of range");
            assertGe(sat, 40, "saturation below 40");
            assertLe(sat, 99, "saturation above 99");
            assertLe(l, 99, "lightness above 99");
            pos = i;
        }
        assertEq(_find(b, "hsl(", pos), b.length, "extra hsl(");
    }

    /// @dev Non-reverting substring search; returns `b.length` when `needle` is absent.
    function _find(bytes memory b, bytes memory needle, uint256 from) internal pure returns (uint256) {
        if (needle.length == 0) return from;
        for (uint256 i = from; i + needle.length <= b.length; i++) {
            uint256 j;
            while (j < needle.length && b[i + j] == needle[j]) j++;
            if (j == needle.length) return i;
        }
        return b.length;
    }

    /// @dev Reads a decimal number starting at `i`; returns the value and the cursor after it.
    function _num(bytes memory b, uint256 i) internal pure returns (uint256 v, uint256 ni) {
        while (i < b.length && b[i] >= 0x30 && b[i] <= 0x39) {
            v = v * 10 + (uint8(b[i]) - 48);
            i++;
        }
        ni = i;
    }
}
