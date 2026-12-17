// SPDX-License-Identifier: WTFPL.ETH
pragma solidity ^0.8.30;

import {Test} from "forge-std/Test.sol";
import {LibBlockiesHarness} from "./LibBlockiesHarness.sol";
import {SvgCells} from "./SvgCells.sol";

/// @notice Cross-compares production (`src/LibBlockies.sol`) against the concat baseline and
///         the vendored upstream `BlockiesReference` renderer — both at the identicon data
///         level (the color of each of the 8x8 cells) and on gas.
contract LibBlockiesCrossTest is Test {
    LibBlockiesHarness internal harness;

    address internal constant ALICE = 0x000000000000000000000000000000000000dEaD;
    address internal constant BOB = 0x7e902C638db299307565062dC7cd0397431BCB11;
    address internal constant CAROL = 0x00000000219ab540356cBB839Cbe05303d7705Fa;

    function setUp() public {
        harness = new LibBlockiesHarness();
    }

    function testFuzz_MatchesUpstream(address who) public view {
        _assertSame(
            SvgCells.pathCells(harness.render(who)),
            SvgCells.referenceCells(harness.renderReference(uint256(uint160(who)))),
            "upstream"
        );
    }

    function testFuzz_MatchesConcat(address who) public view {
        _assertSame(SvgCells.pathCells(harness.render(who)), SvgCells.useCells(harness.renderConcat(who)), "concat");
    }

    /// @dev Edge/known addresses (zero, empty spot group, max, vitalik.eth, Eth2 Deposit,
    ///      0x…dEaD) must match both baselines cell-for-cell.
    function test_EdgeAddresses_MatchUpstreamAndConcat() public view {
        address[6] memory addrs = [
            address(0),
            address(1),
            0xFFfFfFffFFfffFFfFFfFFFFFffFFFffffFfFFFfF,
            0xd8dA6BF26964aF9D7eEd9e03E53415D37aA96045,
            0x00000000219ab540356cBB839Cbe05303d7705Fa,
            0x000000000000000000000000000000000000dEaD
        ];
        for (uint256 i; i < addrs.length; i++) {
            uint256[64] memory ours = SvgCells.pathCells(harness.render(addrs[i]));
            _assertSame(ours, SvgCells.referenceCells(harness.renderReference(uint256(uint160(addrs[i])))), "upstream");
            _assertSame(ours, SvgCells.useCells(harness.renderConcat(addrs[i])), "concat");
        }
    }

    function testFuzz_GasBeatsBaselines(address who) public view {
        uint256 ours = _measure(0, who);
        uint256 concatGas = _measure(1, who);
        uint256 refGas = _measure(2, who);

        assertLt(ours, concatGas, "not cheaper than concat baseline");
        assertLt(ours, refGas, "not cheaper than upstream");
    }

    function test_Gas_AssemblyVsConcatVsReference() public {
        uint256 assemblyGas = _measure(0, ALICE);
        uint256 concatGas = _measure(1, ALICE);
        uint256 refGas = _measure(2, ALICE);

        emit log_named_uint("assembly  (src/LibBlockies)", assemblyGas);
        emit log_named_uint("concat    (baseline)     ", concatGas);
        emit log_named_uint("reference (upstream)     ", refGas);
        emit log_named_uint("assembly vs concat saved", _saved(concatGas, assemblyGas));
        emit log_named_uint("assembly vs upstream saved", _saved(refGas, assemblyGas));

        assertLt(assemblyGas, concatGas, "assembly must beat concat");
        assertLt(assemblyGas, refGas, "assembly must beat upstream");
    }

    function test_Gas_MultiAddressTotals() public {
        address[3] memory addrs = [ALICE, BOB, CAROL];
        uint256 assemblyGas;
        uint256 concatGas;
        uint256 refGas;
        for (uint256 i; i < addrs.length; i++) {
            assemblyGas += _measure(0, addrs[i]);
            concatGas += _measure(1, addrs[i]);
            refGas += _measure(2, addrs[i]);
        }

        emit log_named_uint("assembly total ", assemblyGas);
        emit log_named_uint("concat total   ", concatGas);
        emit log_named_uint("reference total", refGas);
        emit log_named_uint("saved vs concat  ", _saved(concatGas, assemblyGas));
        emit log_named_uint("saved vs upstream", _saved(refGas, assemblyGas));

        assertLt(assemblyGas, concatGas);
        assertLt(assemblyGas, refGas);
    }

    function _assertSame(uint256[64] memory a, uint256[64] memory b, string memory label) internal pure {
        for (uint256 i; i < 64; i++) {
            assertEq(a[i], b[i], label);
        }
    }

    function _saved(uint256 high, uint256 low) internal pure returns (uint256) {
        return high > low ? high - low : 0;
    }

    /// @param kind 0 = assembly, 1 = concat, 2 = reference
    function _measure(uint8 kind, address who) internal view returns (uint256 used) {
        uint256 before = gasleft();
        if (kind == 0) {
            harness.render(who);
        } else if (kind == 1) {
            harness.renderConcat(who);
        } else {
            harness.renderReference(uint256(uint160(who)));
        }
        used = before - gasleft();
    }
}
