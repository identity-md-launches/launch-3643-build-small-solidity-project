// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {SeatPortraits} from "../../src/SeatPortraits.sol";
import {GasMeter, SeededGasMeter} from "./GasMeter.sol";

/// @notice The one mint that pays to initialise the collection's counters and both IMD balances.
contract SeatPortraitsFirstEverMintGasTest is GasMeter {
    function testGas_mint_firstMintOfCollection() public {
        (bytes32 jpg, bytes32 webp) = _hashesFor(1999);
        Measured memory m = _send(
            "SeatPortraits|mint|first mint of the collection (seat 1999, 3-sibling proof, empty IMD destinations)",
            alice,
            address(portraits),
            abi.encodeCall(SeatPortraits.mint, (1999, jpg, webp, _proofFor(tree, 1999), ACK))
        );

        assertTrue(m.ok);
        assertEq(abi.decode(m.ret, (uint256)), 1);
        assertEq(portraits.totalSupply(), 1);
        assertEq(imd.balanceOf(burnSink), DEFAULT_PRICE / 2);
        assertEq(imd.balanceOf(payee), DEFAULT_PRICE - DEFAULT_PRICE / 2);
        _assertNoCustody(portraits, imd);
    }
}

/// @notice Whether anything a user pays for grows with the length of a seat's keeper history.
/// @dev Seat 0 has had fifty holders and each minted. A fifty-first holds the seat and has not.
contract SeatPortraitsKeeperHistoryGasTest is GasMeter {
    uint256 internal constant KEEPERS = 50;
    address internal next;

    function setUp() public override {
        super.setUp();
        address holder = alice;
        for (uint256 i = 1; i <= KEEPERS; ++i) {
            address keeper = _keeper(i);
            _fund(keeper);
            _transferSeat(0, holder, keeper);
            holder = keeper;
            if (i == 1) _mintFirst(0, keeper);
            else _mintAgain(0, keeper);
        }
        // More than one price, so that the mint does not also earn a refund for emptying the
        // minter's balance and allowance.
        next = makeAddr("next");
        imd.mint(next, BALANCE);
        _approve(next, BALANCE);
        _transferSeat(0, holder, next);
    }

    function _keeper(uint256 index) internal pure returns (address) {
        return address(uint160(uint256(keccak256(abi.encode("keeper", index)))));
    }

    function _fund(address keeper) internal {
        imd.mint(keeper, DEFAULT_PRICE);
        _approve(keeper, DEFAULT_PRICE);
    }

    function testGas_keepersOf_fiftyKeepers() public {
        bytes memory ret = _read(
            "SeatPortraits|keepersOf|seat with 50 keepers",
            address(portraits),
            abi.encodeWithSignature("keepersOf(uint256)", 0)
        );
        address[] memory keepers = abi.decode(ret, (address[]));
        assertEq(keepers.length, KEEPERS);
        assertEq(keepers[0], _keeper(1));
        assertEq(keepers[KEEPERS - 1], _keeper(KEEPERS));
    }

    function testGas_keeperCount_fiftyKeepers() public {
        bytes memory ret = _read(
            "SeatPortraits|keeperCount|seat with 50 keepers",
            address(portraits),
            abi.encodeWithSignature("keeperCount(uint256)", 0)
        );
        assertEq(abi.decode(ret, (uint256)), KEEPERS);
    }

    function testGas_tokenURI_fiftiethKeeper() public {
        bytes memory ret = _read(
            "SeatPortraits|tokenURI|seat 0, keeper 50 of 50",
            address(portraits),
            abi.encodeWithSignature("tokenURI(uint256)", KEEPERS)
        );
        assertGt(bytes(abi.decode(ret, (string))).length, 0);
        assertEq(portraits.keeperIndexOf(KEEPERS), KEEPERS);
    }

    function testGas_mint_fiftyFirstKeeper() public {
        Measured memory m = _send(
            "SeatPortraits|mint|mint of an already-proven seat (seat 0, keeper 51, minter's first print)",
            next,
            address(portraits),
            abi.encodeCall(SeatPortraits.mint, (0, bytes32(0), bytes32(0), new bytes32[](0), ACK))
        );
        assertTrue(m.ok);
        assertEq(portraits.keeperIndexOf(abi.decode(m.ret, (uint256))), KEEPERS + 1);
        assertEq(portraits.keeperCount(0), KEEPERS + 1);
        _assertNoCustody(portraits, imd);
    }
}

/// @notice First mints against a tree over all 2,000 seats, where a proof has 10 or 11 siblings.
/// @dev The tree has the OpenZeppelin layout (2n - 1 nodes, leaves at the end, sorted pairs) but
///      leaves stay in seat order rather than sorted by hash. Verification cannot tell the
///      difference and the proof lengths are the same: the 1,952 deepest leaves take 11 siblings
///      and the other 48 take 10.
contract SeatPortraitsFullTreeGasTest is GasMeter {
    uint256 internal constant SEATS = 2000;

    SeatPortraits internal full;
    bytes32[] internal deepProof;
    bytes32[] internal shallowProof;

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
        vm.prank(alice);
        imd.approve(address(full), BALANCE);
        vm.prank(bob);
        imd.approve(address(full), BALANCE);

        // An earlier sale, so that the measured mints are not also the collection's first.
        (bytes32 firstJpg, bytes32 firstWebp) = _hashesFor(0);
        vm.prank(alice);
        full.mint(0, firstJpg, firstWebp, _proofAt(nodes, nodes.length - 1), ACK);

        identity.mint(bob, 7);
        identity.mint(bob, 1998);
        deepProof = _proofAt(nodes, nodes.length - 1 - 7);
        shallowProof = _proofAt(nodes, nodes.length - 1 - 1998);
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

    function _mintFromFullTree(string memory row, uint256 seatId, bytes32[] memory proof) internal {
        (bytes32 jpg, bytes32 webp) = _hashesFor(seatId);
        Measured memory m =
            _send(row, bob, address(full), abi.encodeCall(SeatPortraits.mint, (seatId, jpg, webp, proof, ACK)));

        assertTrue(m.ok);
        assertEq(abi.decode(m.ret, (uint256)), 2);
        assertEq(full.ownerOf(2), bob);
        (bytes32 storedJpg, bytes32 storedWebp) = full.hashesOf(seatId);
        assertEq(storedJpg, jpg);
        assertEq(storedWebp, webp);
        _assertNoCustody(full, imd);
    }

    function testGas_mint_firstMintOfSeat_elevenSiblingProof() public {
        bytes32[] memory proof = deepProof;
        assertEq(proof.length, 11);
        _mintFromFullTree(
            "SeatPortraits|mint|first mint of a seat (seat 7, 11-sibling proof from a 2,000-seat tree, minter's first print)",
            7,
            proof
        );
    }

    function testGas_mint_firstMintOfSeat_tenSiblingProof() public {
        bytes32[] memory proof = shallowProof;
        assertEq(proof.length, 10);
        _mintFromFullTree(
            "SeatPortraits|mint|first mint of a seat (seat 1998, 10-sibling proof from a 2,000-seat tree, minter's first print)",
            1998,
            proof
        );
    }
}

/// @notice The same two mints as SeatPortraitsMintGasTest with a payment token that costs nothing.
/// @dev The difference from the figures there is what MockIMD's two `transferFrom` calls cost.
///      The real IMD is another contract and will cost something else; the rest of the mint will not.
contract SeatPortraitsFreeTokenMintGasTest is SeededGasMeter {
    function setUp() public override {
        super.setUp();
        // PUSH1 1, PUSH0-free MSTORE at 0, RETURN 32 bytes: answers `true` to every call.
        vm.etch(address(imd), hex"600160005260206000f3");
    }

    function testGas_mint_firstMintOfSeat_freeToken() public {
        (bytes32 jpg, bytes32 webp) = _hashesFor(1998);
        Measured memory m = _send(
            "SeatPortraits|mint|first mint of a seat (seat 1998, 3-sibling proof) with a token whose transferFrom costs nothing",
            bob,
            address(portraits),
            abi.encodeCall(SeatPortraits.mint, (1998, jpg, webp, _proofFor(tree, 1998), ACK))
        );
        assertTrue(m.ok);
        assertEq(portraits.ownerOf(abi.decode(m.ret, (uint256))), bob);
        assertTrue(portraits.isProven(1998));
    }

    function testGas_mint_alreadyProvenSeat_freeToken() public {
        Measured memory m = _send(
            "SeatPortraits|mint|mint of an already-proven seat (seat 1999, keeper 2) with a token whose transferFrom costs nothing",
            bob,
            address(portraits),
            abi.encodeCall(SeatPortraits.mint, (1999, bytes32(0), bytes32(0), new bytes32[](0), ACK))
        );
        assertTrue(m.ok);
        assertEq(portraits.keeperIndexOf(abi.decode(m.ret, (uint256))), 2);
    }
}
