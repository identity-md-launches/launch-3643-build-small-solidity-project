// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {SeatPortraits} from "../../src/SeatPortraits.sol";
import {DelegateGasMeter} from "./DelegateGasMeter.sol";

/// @notice Shared by the contracts below, which are split so that each stays under 24,576 bytes.
abstract contract DelegateRevertMeter is DelegateGasMeter {
    /// @dev One builder for every reverting call, so that the encoding is compiled once per contract.
    ///      `withProof` sends the seat's hashes and proof, otherwise zero hashes and an empty proof;
    ///      `jpgFlip` is xor-ed into the jpg hash to spoil it.
    function _build(address vault, uint256 seatId, bool withProof, uint256 jpgFlip, bytes32 ack)
        internal
        view
        returns (bytes memory)
    {
        bytes32 jpg;
        bytes32 webp;
        bytes32[] memory proof;
        if (withProof) {
            (jpg, webp) = _hashesFor(seatId);
            jpg ^= bytes32(jpgFlip);
            proof = _proofFor(tree, seatId);
        }
        return abi.encodeCall(SeatPortraits.mintAsDelegate, (vault, seatId, jpg, webp, proof, ack));
    }

    /// @dev Measures the call first, then checks the error and that nothing was minted or paid.
    function _expect(string memory scenario, address caller, bytes memory data, bytes4 selector) internal {
        _reverts(
            string.concat("SeatPortraits|mintAsDelegate|reverts ", scenario), caller, address(portraits), data, selector
        );
        assertEq(portraits.totalSupply(), 2);
        assertFalse(portraits.isProven(1998));
        assertFalse(portraits.isProven(1996));
        assertFalse(portraits.isProven(0));
        assertEq(portraits.keeperCount(1999), 1);
        assertEq(portraits.balanceOf(bob), 0);
        assertEq(imd.balanceOf(caller), BALANCE);
        assertEq(imd.balanceOf(bob), BALANCE);
        assertEq(imd.allowance(bob, address(portraits)), BALANCE);
        _assertNoCustody(portraits, imd);
    }
}

/// @notice Gas of `mintAsDelegate` on the reverts that need no outside call.
contract SeatPortraitsDelegateInputRevertGasTest is DelegateRevertMeter {
    function testGas_mintAsDelegate_revertsSeatOutOfRange() public {
        _expect(
            "SeatOutOfRange (seat 2000)",
            hotAll,
            _build(bob, 2000, false, 0, ACK),
            SeatPortraits.SeatOutOfRange.selector
        );
    }

    function testGas_mintAsDelegate_revertsInvalidAcknowledgement() public {
        _expect(
            "InvalidAcknowledgement",
            hotAll,
            _build(bob, 1998, true, 0, bytes32(uint256(ACK) ^ 1)),
            SeatPortraits.InvalidAcknowledgement.selector
        );
    }
}

/// @notice Gas of `mintAsDelegate` on the two reverts about the named vault: it already has a print
///         of the seat, or it does not hold the seat.
contract SeatPortraitsDelegateVaultRevertGasTest is DelegateRevertMeter {
    /// @dev alice minted seat 1999 herself and has since moved the seat on; her delegate cannot mint it again.
    function testGas_mintAsDelegate_revertsAlreadyMinted() public {
        _expect(
            "AlreadyMinted (vault is keeper 1 of seat 1999, minted directly)",
            hotAll,
            _build(alice, 1999, false, 0, ACK),
            SeatPortraits.AlreadyMinted.selector
        );
    }

    /// @dev hotAll does hold alice's whole wallet, but alice does not hold seat 1998.
    function testGas_mintAsDelegate_revertsNotSeatHolder() public {
        _expect(
            "NotSeatHolder (valid proof and a live delegation, but the named vault does not hold the seat)",
            hotAll,
            _build(alice, 1998, true, 0, ACK),
            SeatPortraits.NotSeatHolder.selector
        );
    }

    function testGas_mintAsDelegate_revertsNotSeatHolderForUnmintedSeat() public {
        _expect(
            "NotSeatHolder (identity.ownerOf reverts for the seat)",
            hotAll,
            _build(bob, 1, true, 0, ACK),
            SeatPortraits.NotSeatHolder.selector
        );
    }
}

/// @notice Gas of `mintAsDelegate` on the art-proof reverts, which come after the registry has said yes.
contract SeatPortraitsDelegateArtRevertGasTest is DelegateRevertMeter {
    function testGas_mintAsDelegate_revertsInvalidArtProof() public {
        _expect(
            "InvalidArtProof (delegateAll, wrong jpg hash, 3-sibling proof)",
            hotAll,
            _build(bob, 1998, true, 1, ACK),
            SeatPortraits.InvalidArtProof.selector
        );
    }

    function testGas_mintAsDelegate_revertsUnexpectedArtProof() public {
        _expect(
            "UnexpectedArtProof (delegateAll, hashes and proof on a proven seat)",
            hotAll,
            _build(bob, 1999, true, 0, ACK),
            SeatPortraits.UnexpectedArtProof.selector
        );
    }
}

/// @notice Gas of `mintAsDelegate` when the registry does not vouch for the caller.
contract SeatPortraitsDelegateNotDelegateGasTest is DelegateRevertMeter {
    function testGas_mintAsDelegate_revertsNotDelegate_noDelegation() public {
        _expect(
            "NotDelegate (caller has no delegation from the vault)",
            stranger,
            _build(bob, 1998, true, 0, ACK),
            SeatPortraits.NotDelegate.selector
        );
    }

    function testGas_mintAsDelegate_revertsNotDelegate_rightsSpecificDelegation() public {
        _expect(
            "NotDelegate (caller holds delegateAll for the right \"mint\" only)",
            hotRights,
            _build(bob, 1998, true, 0, ACK),
            SeatPortraits.NotDelegate.selector
        );
        // The delegation is live for that right; it is the empty-rights check that it does not pass.
        assertTrue(registry.checkDelegateForAll(hotRights, bob, bytes32("mint")));
        assertFalse(registry.checkDelegateForAll(hotRights, bob, NO_RIGHTS));
    }

    function testGas_mintAsDelegate_revertsNotDelegate_revokedDelegation() public {
        _expect(
            "NotDelegate (delegateAll was revoked)",
            hotRevoked,
            _build(bob, 1998, true, 0, ACK),
            SeatPortraits.NotDelegate.selector
        );
    }

    /// @dev hotToken holds seats 1998 and 1999 of bob's, not seat 0.
    function testGas_mintAsDelegate_revertsNotDelegate_delegationForAnotherSeat() public {
        _expect(
            "NotDelegate (caller holds delegateERC721 for other seats of the vault)",
            hotToken,
            _build(bob, 0, true, 0, ACK),
            SeatPortraits.NotDelegate.selector
        );
    }
}

/// @notice `mintAsDelegate` by a seat holder that has delegated nothing, and with no registry at all.
contract SeatPortraitsDelegateNoRegistryGasTest is DelegateRevertMeter {
    function setUp() public override {
        super.setUp();
        vm.etch(REGISTRY, "");
        assertEq(REGISTRY.code.length, 0);
    }

    function testGas_mintAsDelegate_revertsNotDelegate_noCodeAtRegistry() public {
        _expect(
            "NotDelegate (no code at the registry address)",
            hotAll,
            _build(bob, 1998, true, 0, ACK),
            SeatPortraits.NotDelegate.selector
        );
    }

    /// @dev The direct path does not depend on the registry existing.
    function testGas_mint_firstMintOfSeat_noCodeAtRegistry() public {
        (bytes32 jpg, bytes32 webp) = _hashesFor(1998);
        Measured memory m = _send(
            "SeatPortraits|mint|first mint of a seat with no code at the registry address (seat 1998, 3-sibling proof, minter's first print)",
            bob,
            address(portraits),
            abi.encodeCall(SeatPortraits.mint, (1998, jpg, webp, _proofFor(tree, 1998), ACK))
        );
        assertTrue(m.ok);
        assertEq(portraits.ownerOf(abi.decode(m.ret, (uint256))), bob);
        _assertNoCustody(portraits, imd);
    }
}

/// @notice Two reverts about who pays and who asks.
contract SeatPortraitsDelegatePayerRevertGasTest is DelegateRevertMeter {
    /// @dev The vault has approved the collection and the delegate has not: the vault's allowance is not used.
    function testGas_mintAsDelegate_revertsOnMissingAllowance() public {
        _expect(
            "TransferFromFailed (delegateAll, first mint, delegate has no IMD allowance, vault has one)",
            broke,
            _build(bob, 1998, true, 0, ACK),
            TRANSFER_FROM_FAILED
        );
        assertFalse(portraits.hasMinted(1998, bob));
    }

    /// @dev No special case for the seat holder: carol holds seat 1996, has 10 IMD, and has
    ///      delegated nothing, not even to herself.
    function testGas_mintAsDelegate_revertsNotDelegate_callerIsVault() public {
        _expect(
            "NotDelegate (caller is the seat holder, with no delegation to itself)",
            carol,
            _build(carol, 1996, true, 0, ACK),
            SeatPortraits.NotDelegate.selector
        );
        assertFalse(portraits.hasMinted(1996, carol));
    }
}
