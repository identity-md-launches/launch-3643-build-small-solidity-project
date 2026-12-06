// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {SeatPortraits} from "../../src/SeatPortraits.sol";
import {DelegateGasMeter} from "./DelegateGasMeter.sol";

/// @notice Gas of `SeatPortraits.mintAsDelegate` for the first print of a seat, one test per
///         delegation scope the registry accepts. Same seat, vault and proof as
///         SeatPortraitsMintGasTest.testGas_mint_firstMintOfSeat, so the rows compare directly.
contract SeatPortraitsDelegateFirstMintGasTest is DelegateGasMeter {
    function testGas_mintAsDelegate_firstMintOfSeat_delegateAll() public {
        Measured memory m = _send(
            "SeatPortraits|mintAsDelegate|first mint of a seat, delegate holds delegateAll (seat 1998, 3-sibling proof, vault's first print)",
            hotAll,
            address(portraits),
            _firstDelegated(bob, 1998)
        );
        _assertDelegatedPrint(portraits, m, hotAll, bob, 1998, 1);
        assertTrue(portraits.isProven(1998));
    }

    function testGas_mintAsDelegate_firstMintOfSeat_delegateContract() public {
        Measured memory m = _send(
            "SeatPortraits|mintAsDelegate|first mint of a seat, delegate holds delegateContract (seat 1998, 3-sibling proof, vault's first print)",
            hotContract,
            address(portraits),
            _firstDelegated(bob, 1998)
        );
        _assertDelegatedPrint(portraits, m, hotContract, bob, 1998, 1);
        assertTrue(portraits.isProven(1998));
    }

    function testGas_mintAsDelegate_firstMintOfSeat_delegateERC721() public {
        Measured memory m = _send(
            "SeatPortraits|mintAsDelegate|first mint of a seat, delegate holds delegateERC721 (seat 1998, 3-sibling proof, vault's first print)",
            hotToken,
            address(portraits),
            _firstDelegated(bob, 1998)
        );
        _assertDelegatedPrint(portraits, m, hotToken, bob, 1998, 1);
        assertTrue(portraits.isProven(1998));
    }

    /// @dev No special case for the vault: it is asked for a delegation to itself like anyone else.
    function testGas_mintAsDelegate_firstMintOfSeat_callerIsVault() public {
        Measured memory m = _send(
            "SeatPortraits|mintAsDelegate|first mint of a seat, caller is the vault and has delegated its wallet to itself (seat 1998, 3-sibling proof)",
            bob,
            address(portraits),
            _firstDelegated(bob, 1998)
        );
        _assertDelegatedPrint(portraits, m, bob, bob, 1998, 1);
    }

    function testGas_mintAsDelegate_firstMintOfSeatZero_delegateAll() public {
        Measured memory m = _send(
            "SeatPortraits|mintAsDelegate|first mint of seat 0, delegate holds delegateAll (3-sibling proof, vault's first print)",
            hotAll,
            address(portraits),
            _firstDelegated(bob, 0)
        );
        _assertDelegatedPrint(portraits, m, hotAll, bob, 0, 1);
    }
}

/// @notice Gas of both mint paths on a seat that is already proven, with the registry in place.
contract SeatPortraitsDelegateProvenSeatGasTest is DelegateGasMeter {
    function _assertSecondKeeper(Measured memory m, address delegate) internal view {
        _assertDelegatedPrint(portraits, m, delegate, bob, 1999, 2);
        assertEq(portraits.keeperCount(1999), 2);
        assertEq(portraits.ownerOf(1), alice);
    }

    function testGas_mintAsDelegate_alreadyProvenSeat_delegateAll() public {
        Measured memory m = _send(
            "SeatPortraits|mintAsDelegate|mint of an already-proven seat, delegate holds delegateAll (seat 1999, keeper 2, vault's first print)",
            hotAll,
            address(portraits),
            _laterDelegated(bob, 1999)
        );
        _assertSecondKeeper(m, hotAll);
    }

    function testGas_mintAsDelegate_alreadyProvenSeat_delegateContract() public {
        Measured memory m = _send(
            "SeatPortraits|mintAsDelegate|mint of an already-proven seat, delegate holds delegateContract (seat 1999, keeper 2, vault's first print)",
            hotContract,
            address(portraits),
            _laterDelegated(bob, 1999)
        );
        _assertSecondKeeper(m, hotContract);
    }

    function testGas_mintAsDelegate_alreadyProvenSeat_delegateERC721() public {
        Measured memory m = _send(
            "SeatPortraits|mintAsDelegate|mint of an already-proven seat, delegate holds delegateERC721 (seat 1999, keeper 2, vault's first print)",
            hotToken,
            address(portraits),
            _laterDelegated(bob, 1999)
        );
        _assertSecondKeeper(m, hotToken);
    }

    /// @dev The direct path with the registry deployed and the minter's wallet delegated: the same
    ///      call as SeatPortraitsMintGasTest.testGas_mint_firstMintOfSeat, which runs without one.
    function testGas_mint_firstMintOfSeat_registryPresent() public {
        (bytes32 jpg, bytes32 webp) = _hashesFor(1998);
        Measured memory m = _send(
            "SeatPortraits|mint|first mint of a seat with the registry deployed and the minter's wallet delegated (seat 1998, 3-sibling proof, minter's first print)",
            bob,
            address(portraits),
            abi.encodeCall(SeatPortraits.mint, (1998, jpg, webp, _proofFor(tree, 1998), ACK))
        );
        assertTrue(m.ok);
        assertEq(portraits.ownerOf(abi.decode(m.ret, (uint256))), bob);
        assertEq(imd.balanceOf(bob), BALANCE - DEFAULT_PRICE);
        _assertNoCustody(portraits, imd);
    }

    function testGas_mint_alreadyProvenSeat_registryPresent() public {
        Measured memory m = _send(
            "SeatPortraits|mint|mint of an already-proven seat with the registry deployed and the minter's wallet delegated (seat 1999, keeper 2, minter's first print)",
            bob,
            address(portraits),
            abi.encodeCall(SeatPortraits.mint, (1999, bytes32(0), bytes32(0), new bytes32[](0), ACK))
        );
        assertTrue(m.ok);
        assertEq(portraits.keeperIndexOf(abi.decode(m.ret, (uint256))), 2);
        assertEq(imd.balanceOf(bob), BALANCE - DEFAULT_PRICE);
        _assertNoCustody(portraits, imd);
    }
}

/// @notice Delegated first mints against a tree over all 2,000 seats: the proof a real mint carries.
/// @dev Same tree as SeatPortraitsFullTreeGasTest (OpenZeppelin layout, leaves in seat order).
contract SeatPortraitsDelegateFullTreeGasTest is DelegateGasMeter {
    uint256 internal constant SEATS = 2000;

    SeatPortraits internal full;
    bytes32[] internal deepProof;

    function setUp() public override {
        super.setUp();

        bytes32[] memory nodes = new bytes32[](2 * SEATS - 1);
        for (uint256 seatId; seatId < SEATS; ++seatId) {
            (bytes32 jpg, bytes32 webp) = _hashesFor(seatId);
            nodes[nodes.length - 1 - seatId] = keccak256(bytes.concat(keccak256(abi.encode(seatId, jpg, webp))));
        }
        for (uint256 i = SEATS - 1; i > 0; --i) {
            bytes32 a = nodes[2 * i - 1];
            bytes32 b = nodes[2 * i];
            nodes[i - 1] = a < b ? keccak256(abi.encode(a, b)) : keccak256(abi.encode(b, a));
        }

        full = _deploy(identity, imd, nodes[0], DEFAULT_PRICE);
        address[4] memory payers = [alice, hotAll, hotContract, hotToken];
        for (uint256 i; i < payers.length; ++i) {
            vm.prank(payers[i]);
            imd.approve(address(full), BALANCE);
        }

        // An earlier sale, so that the measured mints are not also this collection's first.
        (bytes32 firstJpg, bytes32 firstWebp) = _hashesFor(1997);
        vm.prank(alice);
        full.mint(1997, firstJpg, firstWebp, _proofAt(nodes, nodes.length - 1 - 1997), ACK);

        identity.mint(bob, 7);
        vm.prank(bob);
        registry.delegateERC721(hotToken, address(identity), 7, NO_RIGHTS, true);
        deepProof = _proofAt(nodes, nodes.length - 1 - 7);
    }

    function _proofAt(bytes32[] memory nodes, uint256 index) internal pure returns (bytes32[] memory proof) {
        uint256 depth;
        for (uint256 i = index; i > 0; i = (i - 1) / 2) {
            ++depth;
        }
        proof = new bytes32[](depth);
        for (uint256 i; i < depth; ++i) {
            proof[i] = nodes[index % 2 == 0 ? index - 1 : index + 1];
            index = (index - 1) / 2;
        }
    }

    function _mintFromFullTree(string memory row, address delegate) internal {
        bytes32[] memory proof = deepProof;
        assertEq(proof.length, 11);
        (bytes32 jpg, bytes32 webp) = _hashesFor(7);
        Measured memory m = _send(
            row, delegate, address(full), abi.encodeCall(SeatPortraits.mintAsDelegate, (bob, 7, jpg, webp, proof, ACK))
        );

        assertTrue(m.ok);
        assertEq(abi.decode(m.ret, (uint256)), 2);
        assertEq(full.ownerOf(2), bob);
        assertEq(full.balanceOf(delegate), 0);
        (bytes32 storedJpg, bytes32 storedWebp) = full.hashesOf(7);
        assertEq(storedJpg, jpg);
        assertEq(storedWebp, webp);
        assertEq(imd.balanceOf(delegate), BALANCE - DEFAULT_PRICE);
        assertEq(imd.balanceOf(bob), BALANCE);
        _assertNoCustody(full, imd);
    }

    function testGas_mintAsDelegate_firstMintOfSeat_elevenSiblingProof_delegateAll() public {
        _mintFromFullTree(
            "SeatPortraits|mintAsDelegate|first mint of a seat, delegate holds delegateAll (seat 7, 11-sibling proof from a 2,000-seat tree, vault's first print)",
            hotAll
        );
    }

    function testGas_mintAsDelegate_firstMintOfSeat_elevenSiblingProof_delegateContract() public {
        _mintFromFullTree(
            "SeatPortraits|mintAsDelegate|first mint of a seat, delegate holds delegateContract (seat 7, 11-sibling proof from a 2,000-seat tree, vault's first print)",
            hotContract
        );
    }

    function testGas_mintAsDelegate_firstMintOfSeat_elevenSiblingProof_delegateERC721() public {
        _mintFromFullTree(
            "SeatPortraits|mintAsDelegate|first mint of a seat, delegate holds delegateERC721 (seat 7, 11-sibling proof from a 2,000-seat tree, vault's first print)",
            hotToken
        );
    }
}

/// @notice Whether a delegated mint gets dearer as the vault and the delegate collect delegations.
/// @dev The vault has 50 more outgoing delegations and the delegate 50 more incoming ones than in
///      SeatPortraitsDelegateFirstMintGasTest. The measured call is otherwise the delegateERC721 one.
contract SeatPortraitsDelegateBusyRegistryGasTest is DelegateGasMeter {
    uint256 internal constant EXTRA = 50;

    function setUp() public override {
        super.setUp();
        for (uint256 i = 1; i <= EXTRA; ++i) {
            address other = address(uint160(uint256(keccak256(abi.encode("other wallet", i)))));
            vm.prank(bob);
            registry.delegateERC721(other, address(identity), i, NO_RIGHTS, true);
            vm.prank(other);
            registry.delegateAll(hotToken, bytes32("unrelated"), true);
        }
        // Seven live delegations from DelegateGasMeter (the revoked one is not listed) and fifty more.
        assertEq(registry.getOutgoingDelegationHashes(bob).length, 7 + EXTRA);
        assertEq(registry.getIncomingDelegationHashes(hotToken).length, 2 + EXTRA);
    }

    function testGas_mintAsDelegate_firstMintOfSeat_fiftyOtherDelegations() public {
        Measured memory m = _send(
            "SeatPortraits|mintAsDelegate|first mint of a seat, delegate holds delegateERC721, vault has 57 live delegations out and the delegate 52 in (seat 1998, 3-sibling proof)",
            hotToken,
            address(portraits),
            _firstDelegated(bob, 1998)
        );
        _assertDelegatedPrint(portraits, m, hotToken, bob, 1998, 1);
    }
}

/// @notice Views on a print that a delegate minted, and the one new view.
contract SeatPortraitsDelegateViewGasTest is DelegateGasMeter {
    uint256 internal tokenId;

    function setUp() public override {
        super.setUp();
        vm.prank(hotAll);
        tokenId = portraits.mintAsDelegate(bob, 1999, bytes32(0), bytes32(0), new bytes32[](0), ACK);
        assertEq(tokenId, 3);
    }

    function testGas_DELEGATE_REGISTRY() public {
        bytes memory ret = _read(
            "SeatPortraits|DELEGATE_REGISTRY|constant",
            address(portraits),
            abi.encodeWithSignature("DELEGATE_REGISTRY()")
        );
        assertEq(abi.decode(ret, (address)), REGISTRY);
    }

    function testGas_tokenURI_delegatedPrint() public {
        bytes memory ret = _read(
            "SeatPortraits|tokenURI|seat 1999, keeper 2, print minted by a delegate",
            address(portraits),
            abi.encodeWithSignature("tokenURI(uint256)", tokenId)
        );
        assertGt(bytes(abi.decode(ret, (string))).length, 0);
        assertEq(portraits.ownerOf(tokenId), bob);
        assertEq(portraits.keeperIndexOf(tokenId), 2);
    }

    function testGas_hasMinted_vaultOfDelegatedPrint() public {
        bytes memory ret = _read(
            "SeatPortraits|hasMinted|vault whose print a delegate minted",
            address(portraits),
            abi.encodeWithSignature("hasMinted(uint256,address)", 1999, bob)
        );
        assertTrue(abi.decode(ret, (bool)));
        assertFalse(portraits.hasMinted(1999, hotAll));
    }

    /// @dev A delegate gets no power over the print it paid for: the vault burns it, the delegate cannot.
    function testGas_burn_delegatedPrintByVault() public {
        Measured memory m = _send(
            "SeatPortraits|burn|vault burns a print that a delegate minted (supply 3 to 2)",
            bob,
            address(portraits),
            abi.encodeWithSignature("burn(uint256)", tokenId)
        );
        assertTrue(m.ok);
        assertEq(portraits.totalSupply(), 2);
        assertEq(portraits.balanceOf(bob), 0);
        assertTrue(portraits.hasMinted(1999, bob));
    }

    function testGas_burn_revertsForDelegate() public {
        _reverts(
            "SeatPortraits|burn|reverts NotTokenOwner (the delegate that minted the print)",
            hotAll,
            address(portraits),
            abi.encodeWithSignature("burn(uint256)", tokenId),
            SeatPortraits.NotTokenOwner.selector
        );
        assertEq(portraits.ownerOf(tokenId), bob);
        assertEq(portraits.totalSupply(), 3);
    }
}
