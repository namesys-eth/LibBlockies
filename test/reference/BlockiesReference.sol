// SPDX-License-Identifier: WTFPL.ETH
pragma solidity ^0.8.30;

/**
 * @title BlockiesReference
 * @notice Reference implementation of wighawag/blockies-nft on-chain Blockies rendering.
 * @dev Vendored verbatim from the pure rendering path of
 *      https://github.com/wighawag/blockies-nft/blob/main/src/Blockies.sol
 *      (installed at lib/blockies-nft). The upstream contract itself is not compilable
 *      under Foundry because it depends on hardhat-only `solidity-kit` imports and the
 *      ERC721/ERC4494 stack; only the self-contained identicon renderer is reproduced here
 *      so it can be used as a gas benchmark baseline.
 *
 *      Output is the upstream SVG data-URI template with pixels/colors written in place.
 *      Used exclusively by tests. Do not use in production.
 */
library BlockiesReference {
    bytes internal constant SVG_TEMPLATE =
        "data:image/svg+xml,<svg%20xmlns='http://www.w3.org/2000/svg'%20shape-rendering='crispEdges'%20width='512'%20height='512'><g%20transform='scale(64)'><path%20fill='hsl(000,000%,000%)'%20d='M0,0h8v8h-8z'/><path%20fill='hsl(000,000%,000%)'%20d='M0,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm-8,1m1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm-8,1m1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm-8,1m1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm-8,1m1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm-8,1m1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm-8,1m1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm-8,1m1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1z'/><path%20fill='hsl(000,000%,000%)'%20d='M0,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm-8,1m1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm-8,1m1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm-8,1m1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm-8,1m1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm-8,1m1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm-8,1m1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm-8,1m1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1zm1,0h1v0h-1z'/></g></svg>";

    uint256 internal constant COLOR_BG_POS = 168;

    uint256 internal constant COLOR_1_POS = 222;
    uint256 internal constant PATH_1_POS = COLOR_1_POS + 18;

    uint256 internal constant COLOR_2_POS = 1067;
    uint256 internal constant PATH_2_POS = COLOR_2_POS + 18;

    // ------------------------------------------------------------------------------------------------------------------
    // DATA AND TYPES
    // ------------------------------------------------------------------------------------------------------------------
    bytes internal constant hexAlphabet = "0123456789abcdef";

    struct Seed {
        int32 s0;
        int32 s1;
        int32 s2;
        int32 s3;
    }

    function _writeUint(bytes memory data, uint256 endPos, uint256 num) internal pure {
        while (num != 0) {
            data[endPos--] = bytes1(uint8(48 + (num % 10)));
            num /= 10;
        }
    }

    function _seedrand(bytes memory seed) internal pure returns (Seed memory randseed) {
        unchecked {
            for (uint256 i = 0; i < seed.length; i++) {
                uint8 j = uint8(i % 4);
                if (j == 0) {
                    randseed.s0 = (randseed.s0 << 5) - randseed.s0 + int32(uint32(uint8(seed[i])));
                } else if (j == 1) {
                    randseed.s1 = (randseed.s1 << 5) - randseed.s1 + int32(uint32(uint8(seed[i])));
                } else if (j == 2) {
                    randseed.s2 = (randseed.s2 << 5) - randseed.s2 + int32(uint32(uint8(seed[i])));
                } else if (j == 3) {
                    randseed.s3 = (randseed.s3 << 5) - randseed.s3 + int32(uint32(uint8(seed[i])));
                }
            }
        }
    }

    function _rand(Seed memory randseed) internal pure returns (uint256 rnd) {
        unchecked {
            int32 t = randseed.s0 ^ int32(randseed.s0 << 11);
            randseed.s0 = randseed.s1;
            randseed.s1 = randseed.s2;
            randseed.s2 = randseed.s3;
            randseed.s3 = randseed.s3 ^ (randseed.s3 >> 19) ^ t ^ (t >> 8);
            rnd = uint32(randseed.s3);
        }
    }

    function _randhsl(Seed memory randseed) internal pure returns (uint16 hue, uint8 saturation, uint8 lightness) {
        unchecked {
            // saturation is the whole color spectrum
            hue = uint16(((_rand(randseed) * 360) / 2147483648));
            // saturation goes from 40 to 100, it avoids greyish colors
            saturation = uint8((_rand(randseed) * 60) / 2147483648 + 40);
            // lightness can be anything from 0 to 100, but probabilities are a bell curve around 50%
            lightness =
                uint8(((_rand(randseed) + _rand(randseed) + _rand(randseed) + _rand(randseed)) * 25) / 2147483648);
        }
    }

    function _setColor(bytes memory metadata, Seed memory randseed, uint8 i) internal pure {
        (uint16 hue, uint8 saturation, uint8 lightness) = _randhsl(randseed);
        uint256 pos = COLOR_BG_POS;
        if (i == 1) {
            pos = COLOR_1_POS;
        } else if (i == 2) {
            pos = COLOR_2_POS;
        }
        _writeUint(metadata, pos + 0, hue);
        _writeUint(metadata, pos + 4, saturation);
        _writeUint(metadata, pos + 9, lightness);
    }

    function _writeUintAsHex(bytes memory data, uint256 endPos, uint256 num) internal pure {
        while (num != 0) {
            data[endPos--] = bytes1(hexAlphabet[num % 16]);
            num /= 16;
        }
    }

    function _addressToString(address who) internal pure returns (string memory) {
        bytes memory addr = "0x0000000000000000000000000000000000000000";
        _writeUintAsHex(addr, 41, uint160(who));
        return string(addr);
    }

    function _setPixel(bytes memory metadata, uint256 x, uint256 y, uint8 color) internal pure {
        uint256 pathPos = 0;
        if (color == 0) {
            return;
        }
        if (color == 1) {
            pathPos = PATH_1_POS;
        } else if (color == 2) {
            pathPos = PATH_2_POS;
        }
        uint256 pos = pathPos + y * 5 + (y * 8 + x) * 12 + 8;
        metadata[pos] = "1";
    }

    function _renderSVG(uint256 tokenID) internal pure returns (bytes memory) {
        bytes memory svg = SVG_TEMPLATE;

        Seed memory randseed = _seedrand(bytes(_addressToString(address(uint160(tokenID)))));

        _setColor(svg, randseed, 1);
        _setColor(svg, randseed, 0);
        _setColor(svg, randseed, 2);

        for (uint256 y = 0; y < 8; y++) {
            uint8 p0 = uint8((_rand(randseed) * 23) / 2147483648 / 10);
            uint8 p1 = uint8((_rand(randseed) * 23) / 2147483648 / 10);
            uint8 p2 = uint8((_rand(randseed) * 23) / 2147483648 / 10);
            uint8 p3 = uint8((_rand(randseed) * 23) / 2147483648 / 10);

            _setPixel(svg, 0, y, p0);
            _setPixel(svg, 1, y, p1);
            _setPixel(svg, 2, y, p2);
            _setPixel(svg, 3, y, p3);
            _setPixel(svg, 4, y, p3);
            _setPixel(svg, 5, y, p2);
            _setPixel(svg, 6, y, p1);
            _setPixel(svg, 7, y, p0);
        }

        return svg;
    }

    /// @dev Convenience wrapper returning the upstream renderer output as a string.
    function render(uint256 tokenID) internal pure returns (string memory) {
        return string(_renderSVG(tokenID));
    }
}
