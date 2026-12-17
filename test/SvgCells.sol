// SPDX-License-Identifier: WTFPL.ETH
pragma solidity ^0.8.30;

import {LibString} from "solady/utils/LibString.sol";

/// @notice Test-only SVG parsers that map a rendered identicon to a canonical per-cell color
///         array (index `row * 8 + col`, packed as `hue << 64 | saturation << 32 | lightness`).
///         Used to cross-compare renderers independently of their markup.
library SvgCells {
    using LibString for *;

    /// @dev Our 8x8 markup: background `<path>` + `<g id="k">` with one unit-square `<path>` per
    ///      color listing left-half cells (x 0..3); the mirror `<use>` covers `7 - x`.
    function pathCells(string memory svg) internal pure returns (uint256[64] memory cells) {
        uint256[3] memory c = _threeHsl(svg);
        for (uint256 i; i < 64; i++) {
            cells[i] = c[0];
        }
        string[] memory parts = svg.split("<path"); // [prefix, bg, color, spot]
        _applySquares(attr(parts[2], 'd="'), cells, c[1]);
        _applySquares(attr(parts[3], 'd="'), cells, c[2]);
    }

    /// @dev Concat baseline: `<rect>` + two `<g fill=...>` groups of `<use x,y>` + mirror. A cell
    ///      absent from both groups shows the rect (background) color.
    function useCells(string memory svg) internal pure returns (uint256[64] memory cells) {
        uint256[3] memory c = _threeHsl(svg);
        (string memory group1, string memory group2) = _useGroups(svg);
        for (uint256 row; row < 8; row++) {
            for (uint256 col; col < 4; col++) {
                string memory tag = string.concat(
                    '<use href="#r" x="', ((col + 1) * 100).toString(), '" y="', ((row + 1) * 100).toString(), '"/>'
                );
                uint256 color = c[0];
                if (group1.contains(tag)) color = c[1];
                else if (group2.contains(tag)) color = c[2];
                cells[row * 8 + col] = color;
                cells[row * 8 + (7 - col)] = color;
            }
        }
    }

    /// @dev Upstream: background path + two cell-mask paths; the k-th `v` digit selects cell `k`.
    function referenceCells(string memory svg) internal pure returns (uint256[64] memory cells) {
        string[] memory parts = svg.split("<path"); // [prefix, bg, color1, color2]
        uint256 bg = _hslPacked(parts[1], indexOf(parts[1], "hsl(", 0));
        uint256 c1 = _hslPacked(parts[2], indexOf(parts[2], "hsl(", 0));
        uint256 c2 = _hslPacked(parts[3], indexOf(parts[3], "hsl(", 0));
        for (uint256 i; i < 64; i++) {
            cells[i] = bg;
        }
        _applyMask(parts[2], cells, c1);
        _applyMask(parts[3], cells, c2);
    }

    /// @dev Substring index; reverts if not found.
    function indexOf(string memory s, string memory needle, uint256 from) internal pure returns (uint256) {
        bytes memory b = bytes(s);
        bytes memory n = bytes(needle);
        if (n.length == 0) return from;
        for (uint256 i = from; i + n.length <= b.length; i++) {
            bool ok = true;
            for (uint256 j; j < n.length; j++) {
                if (b[i + j] != n[j]) {
                    ok = false;
                    break;
                }
            }
            if (ok) return i;
        }
        revert("not found");
    }

    /// @dev Value after `prefix`; the closing quote is the prefix's last char (`d="` or `d='`).
    function attr(string memory s, string memory prefix) internal pure returns (string memory) {
        bytes memory p = bytes(prefix);
        bytes memory b = bytes(s);
        uint256 start = indexOf(s, prefix, 0) + p.length;
        uint256 end = start;
        bytes1 quote = p[p.length - 1];
        while (end < b.length && b[end] != quote) {
            end++;
        }
        return s.slice(start, end);
    }

    function _threeHsl(string memory svg) private pure returns (uint256[3] memory c) {
        uint256 p = indexOf(svg, "hsl(", 0);
        c[0] = _hslPacked(svg, p);
        p = indexOf(svg, "hsl(", p + 4);
        c[1] = _hslPacked(svg, p);
        p = indexOf(svg, "hsl(", p + 4);
        c[2] = _hslPacked(svg, p);
    }

    function _hslPacked(string memory s, uint256 start) private pure returns (uint256) {
        bytes memory b = bytes(s);
        (uint256 h, uint256 i) = _num(b, start + 4);
        (uint256 sat, uint256 j) = _num(b, i + 1); // skip ','
        (uint256 l,) = _num(b, j + 2); // skip '%', ','
        return (h << 64) | (sat << 32) | l;
    }

    function _useGroups(string memory svg) private pure returns (string memory group1, string memory group2) {
        uint256 kStart = indexOf(svg, '<g id="k">', 0);
        uint256 start1 = indexOf(svg, '">', kStart) + 2;
        uint256 sep = indexOf(svg, '</g><g fill="', start1);
        uint256 start2 = indexOf(svg, '">', sep) + 2;
        uint256 end = indexOf(svg, "</g></g><use", start2);
        group1 = svg.slice(start1, sep);
        group2 = svg.slice(start2, end);
    }

    function _applySquares(string memory d, uint256[64] memory cells, uint256 color) private pure {
        bytes memory b = bytes(d);
        uint256 i;
        while (i < b.length) {
            if (b[i] == 0x4d) {
                uint256 x;
                uint256 y;
                (x, i) = _num(b, i + 1);
                (y, i) = _num(b, i + 1); // skip ','
                cells[y * 8 + x] = color;
                cells[y * 8 + (7 - x)] = color;
            } else {
                i++;
            }
        }
    }

    function _applyMask(string memory path, uint256[64] memory cells, uint256 color) private pure {
        bytes memory b = bytes(attr(path, "d='"));
        uint256 cell = 0;
        for (uint256 i; i < b.length && cell < 64; i++) {
            if (b[i] == 0x76) {
                // 'v'
                if (b[i + 1] == 0x31) cells[cell] = color; // '1'
                cell++;
            }
        }
    }

    function _num(bytes memory b, uint256 i) private pure returns (uint256 v, uint256 ni) {
        while (i < b.length && b[i] >= 0x30 && b[i] <= 0x39) {
            v = v * 10 + (uint8(b[i]) - 48);
            i++;
        }
        ni = i;
    }
}
