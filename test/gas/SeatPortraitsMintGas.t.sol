// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {SeatPortraits} from "../../src/SeatPortraits.sol";
import {SeededGasMeter} from "./GasMeter.sol";

/// @notice Gas of `SeatPortraits.mint`, on the paths that succeed.
contract SeatPortraitsMintGasTest is SeededGasMeter {
    function _firstMintCall(uint256 seatId) internal view returns (bytes memory) {
        (bytes32 jpg, bytes32 webp) = _hashesFor(seatId);
        return abi.encodeCall(SeatPortraits.mint, (seatId, jpg, webp, _proofFor(tree, seatId), ACK));
    }

    function _laterMintCall(uint256 seatId) internal pure returns (bytes memory) {
        return abi.encodeCall(SeatPortraits.mint, (seatId, bytes32(0), bytes32(0), new bytes32[](0), ACK));
    }

    function testGas_mint_firstMintOfSeat() public {
        Measured memory m = _send(
            "SeatPortraits|mint|first mint of a seat (seat 1998, 3-sibling proof, minter's first print)",
            bob,
            address(portraits),
            _firstMintCall(1998)
        );

        assertTrue(m.ok);
        assertEq(abi.decode(m.ret, (uint256)), 3);
        assertEq(portraits.ownerOf(3), bob);
        assertEq(portraits.keeperIndexOf(3), 1);
        assertTrue(portraits.isProven(1998));
        assertEq(imd.balanceOf(bob), BALANCE - DEFAULT_PRICE);
        _assertNoCustody(portraits, imd);
    }

    function testGas_mint_alreadyProvenSeat() public {
        Measured memory m = _send(
            "SeatPortraits|mint|mint of an already-proven seat (seat 1999, keeper 2, minter's first print)",
            bob,
            address(portraits),
            _laterMintCall(1999)
        );

        assertTrue(m.ok);
        assertEq(abi.decode(m.ret, (uint256)), 3);
        assertEq(portraits.keeperIndexOf(3), 2);
        assertEq(portraits.keeperCount(1999), 2);
        assertEq(portraits.ownerOf(1), alice);
        assertEq(imd.balanceOf(bob), BALANCE - DEFAULT_PRICE);
        _assertNoCustody(portraits, imd);
    }

    function testGas_mint_firstMintOfSeatZero() public {
        Measured memory m = _send(
            "SeatPortraits|mint|first mint of seat 0 (3-sibling proof, minter's first print)",
            bob,
            address(portraits),
            _firstMintCall(0)
        );

        assertTrue(m.ok);
        assertEq(portraits.seatOf(abi.decode(m.ret, (uint256))), 0);
        assertTrue(portraits.isProven(0));
        _assertNoCustody(portraits, imd);
    }

    function testGas_mint_firstMintOfSeatByWalletHoldingAPrint() public {
        Measured memory m = _send(
            "SeatPortraits|mint|first mint of a seat (seat 1997, 3-sibling proof, minter already holds a print)",
            alice,
            address(portraits),
            _firstMintCall(1997)
        );

        assertTrue(m.ok);
        assertEq(portraits.balanceOf(alice), 2);
        assertEq(portraits.seatOf(abi.decode(m.ret, (uint256))), 1997);
        _assertNoCustody(portraits, imd);
    }
}

/// @notice Gas of `SeatPortraits.mint` on the paths that revert: what a failed transaction burns.
contract SeatPortraitsMintRevertGasTest is SeededGasMeter {
    function _call(uint256 seatId, bytes32 jpg, bytes32 webp, bytes32[] memory proof, bytes32 ack)
        internal
        pure
        returns (bytes memory)
    {
        return abi.encodeCall(SeatPortraits.mint, (seatId, jpg, webp, proof, ack));
    }

    function _valid(uint256 seatId) internal view returns (bytes32 jpg, bytes32 webp, bytes32[] memory proof) {
        (jpg, webp) = _hashesFor(seatId);
        proof = _proofFor(tree, seatId);
    }

    function _assertNothingMinted() internal view {
        assertEq(portraits.totalSupply(), 2);
        assertFalse(portraits.isProven(1998));
        assertFalse(portraits.isProven(1996));
        assertEq(portraits.keeperCount(1999), 1);
        _assertNoCustody(portraits, imd);
    }

    function testGas_mint_revertsSeatOutOfRange() public {
        Measured memory m = _send(
            "SeatPortraits|mint|reverts SeatOutOfRange (seat 2000)",
            bob,
            address(portraits),
            _call(2000, bytes32(0), bytes32(0), new bytes32[](0), ACK)
        );
        assertFalse(m.ok);
        assertEq(_selector(m), SeatPortraits.SeatOutOfRange.selector);
        _assertNothingMinted();
    }

    function testGas_mint_revertsInvalidAcknowledgement() public {
        (bytes32 jpg, bytes32 webp, bytes32[] memory proof) = _valid(1998);
        Measured memory m = _send(
            "SeatPortraits|mint|reverts InvalidAcknowledgement",
            bob,
            address(portraits),
            _call(1998, jpg, webp, proof, bytes32(uint256(ACK) ^ 1))
        );
        assertFalse(m.ok);
        assertEq(_selector(m), SeatPortraits.InvalidAcknowledgement.selector);
        _assertNothingMinted();
    }

    function testGas_mint_revertsAlreadyMinted() public {
        Measured memory m = _send(
            "SeatPortraits|mint|reverts AlreadyMinted (keeper 1 of seat 1999 again)",
            alice,
            address(portraits),
            _call(1999, bytes32(0), bytes32(0), new bytes32[](0), ACK)
        );
        assertFalse(m.ok);
        assertEq(_selector(m), SeatPortraits.AlreadyMinted.selector);
        _assertNothingMinted();
    }

    function testGas_mint_revertsNotSeatHolder() public {
        (bytes32 jpg, bytes32 webp, bytes32[] memory proof) = _valid(1998);
        Measured memory m = _send(
            "SeatPortraits|mint|reverts NotSeatHolder (valid proof, another wallet's seat)",
            alice,
            address(portraits),
            _call(1998, jpg, webp, proof, ACK)
        );
        assertFalse(m.ok);
        assertEq(_selector(m), SeatPortraits.NotSeatHolder.selector);
        _assertNothingMinted();
    }

    function testGas_mint_revertsNotSeatHolderForUnmintedSeat() public {
        (bytes32 jpg, bytes32 webp, bytes32[] memory proof) = _valid(1);
        Measured memory m = _send(
            "SeatPortraits|mint|reverts NotSeatHolder (identity.ownerOf reverts for the seat)",
            bob,
            address(portraits),
            _call(1, jpg, webp, proof, ACK)
        );
        assertFalse(m.ok);
        assertEq(_selector(m), SeatPortraits.NotSeatHolder.selector);
        _assertNothingMinted();
    }

    function testGas_mint_revertsInvalidArtProof() public {
        (bytes32 jpg, bytes32 webp, bytes32[] memory proof) = _valid(1998);
        Measured memory m = _send(
            "SeatPortraits|mint|reverts InvalidArtProof (wrong jpg hash, 3-sibling proof)",
            bob,
            address(portraits),
            _call(1998, bytes32(uint256(jpg) ^ 1), webp, proof, ACK)
        );
        assertFalse(m.ok);
        assertEq(_selector(m), SeatPortraits.InvalidArtProof.selector);
        _assertNothingMinted();
    }

    function testGas_mint_revertsUnexpectedArtProof() public {
        (bytes32 jpg, bytes32 webp, bytes32[] memory proof) = _valid(1999);
        Measured memory m = _send(
            "SeatPortraits|mint|reverts UnexpectedArtProof (hashes and proof on a proven seat)",
            bob,
            address(portraits),
            _call(1999, jpg, webp, proof, ACK)
        );
        assertFalse(m.ok);
        assertEq(_selector(m), SeatPortraits.UnexpectedArtProof.selector);
        _assertNothingMinted();
    }

    function testGas_mint_revertsOnMissingAllowance() public {
        (bytes32 jpg, bytes32 webp, bytes32[] memory proof) = _valid(1996);
        Measured memory m = _send(
            "SeatPortraits|mint|reverts TransferFromFailed (first mint, no IMD allowance)",
            carol,
            address(portraits),
            _call(1996, jpg, webp, proof, ACK)
        );
        assertFalse(m.ok);
        assertEq(_selector(m), TRANSFER_FROM_FAILED);
        assertEq(imd.balanceOf(carol), BALANCE);
        assertFalse(portraits.hasMinted(1996, carol));
        _assertNothingMinted();
    }
}
