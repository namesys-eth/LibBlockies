// SPDX-License-Identifier: WTFPL.ETH
pragma solidity ^0.8.30;

import {LibBlockies} from "../src/LibBlockies.sol";
import {BlockiesConcat} from "./reference/BlockiesConcat.sol";
import {BlockiesReference} from "./reference/BlockiesReference.sol";

/// @dev Thin external wrapper so internal library functions are not inlined into the
///      caller and gas can be measured through a real call boundary.
contract LibBlockiesHarness {
    function render(address who) external pure returns (string memory) {
        return LibBlockies.generate(who);
    }

    function renderFragment(address who) external pure returns (string memory fragment, string memory bgColor) {
        return LibBlockies.generateFragment(who);
    }

    function renderConcat(address who) external pure returns (string memory) {
        return BlockiesConcat.generate(who);
    }

    function renderReference(uint256 tokenID) external pure returns (string memory) {
        return BlockiesReference.render(tokenID);
    }
}
