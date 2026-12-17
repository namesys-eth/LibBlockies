// SPDX-License-Identifier: WTFPL.ETH
pragma solidity ^0.8.30;

import {Test} from "forge-std/Test.sol";
import {LibString} from "solady/utils/LibString.sol";
import {LibBlockiesHarness} from "./LibBlockiesHarness.sol";

/// @notice Writes rendered SVGs to `test/data/` so optimized output can be eyeballed and
///         diffed against the vendored upstream reference renderer.
///         Run with `forge test --match-path test/BlockiesArtifacts.t.sol -vvv`.
contract LibBlockiesArtifactsTest is Test {
    using LibString for string;

    string internal constant DIR = "test/data";
    uint256 internal constant DATA_URI_PREFIX_LEN = 19; // "data:image/svg+xml,"

    LibBlockiesHarness internal harness;

    function setUp() public {
        harness = new LibBlockiesHarness();
        vm.createDir(DIR, true);
    }

    function test_WriteSvgArtifacts() public {
        _writeArtifacts("vitalik", 0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045);
        _writeArtifacts("deposit", 0x00000000219ab540356cBB839Cbe05303d7705Fa);
        _writeArtifacts("dead", 0x000000000000000000000000000000000000dEaD);
        _writeArtifacts("zero", address(0));
    }

    function _writeArtifacts(string memory name, address who) internal {
        vm.writeFile(string.concat(DIR, "/", name, ".optimized.svg"), harness.render(who));
        vm.writeFile(
            string.concat(DIR, "/", name, ".reference.svg"),
            _decodeReference(harness.renderReference(uint256(uint160(who))))
        );
    }

    /// @dev Strip the `data:image/svg+xml,` prefix and percent-decode `%20` so the upstream
    ///      output is a standalone, viewable SVG document.
    function _decodeReference(string memory dataUri) internal pure returns (string memory) {
        return dataUri.slice(DATA_URI_PREFIX_LEN).replace("%20", " ");
    }
}
