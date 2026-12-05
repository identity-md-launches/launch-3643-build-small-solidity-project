// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {SeatPortraits} from "../src/SeatPortraits.sol";
import {MockIdentity, MockIMD} from "./mocks/SeatPortraitMocks.sol";

abstract contract SeatArtFixture {
    string internal constant DISCLAIMER_TEXT =
        "Art only. Not a seat, not from the IMD team. No rewards, no rights, no roadmap. Made for fun.";
    bytes32 internal constant ACK = keccak256(bytes(DISCLAIMER_TEXT));

    function _hashesFor(uint256 seatId) internal pure returns (bytes32 jpg, bytes32 webp) {
        return (sha256(abi.encode("jpg", seatId)), sha256(abi.encode("webp", seatId)));
    }

    function _leafFor(uint256 seatId) private pure returns (bytes32) {
        (bytes32 jpg, bytes32 webp) = _hashesFor(seatId);
        return keccak256(abi.encode(keccak256(abi.encode(seatId, jpg, webp))));
    }

    function _buildTree(uint256 firstSeat) internal pure returns (bytes32[15] memory nodes) {
        // Use the standard tree layout, placing ascending leaf hashes from the end of the array.
        for (uint256 i; i < 8; ++i) {
            bytes32 leaf = _leafFor((firstSeat + i) % 2000);
            uint256 index = 14 - i;
            while (index < 14 && leaf < nodes[index + 1]) {
                nodes[index] = nodes[index + 1];
                ++index;
            }
            nodes[index] = leaf;
        }

        for (uint256 i = 7; i > 0; --i) {
            uint256 parent = i - 1;
            bytes32 a = nodes[2 * parent + 1];
            bytes32 b = nodes[2 * parent + 2];
            nodes[parent] = a < b ? keccak256(abi.encode(a, b)) : keccak256(abi.encode(b, a));
        }
    }

    function _proofFor(bytes32[15] memory nodes, uint256 seatId) internal pure returns (bytes32[] memory proof) {
        bytes32 leaf = _leafFor(seatId);
        uint256 index = 7;
        while (index < nodes.length && nodes[index] != leaf) ++index;
        assert(index < nodes.length);

        proof = new bytes32[](3);
        for (uint256 i; i < proof.length; ++i) {
            proof[i] = nodes[index % 2 == 0 ? index - 1 : index + 1];
            index = (index - 1) / 2;
        }
    }
}

abstract contract SeatPortraitsFixture is Test, SeatArtFixture {
    uint256 internal constant DEFAULT_PRICE = 2e18;
    uint256 internal constant BALANCE = 10e18;
    string internal constant ART_BASE = "ar://abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQ/";
    string internal constant EXTERNAL_BASE = "https://portraits.example/seats/";

    MockIdentity internal identity;
    MockIMD internal imd;
    SeatPortraits internal portraits;
    address internal alice;
    address internal bob;
    address internal burnSink;
    address internal payee;

    bytes32[15] internal tree;

    function setUp() public virtual {
        alice = makeAddr("alice");
        bob = makeAddr("bob");
        burnSink = makeAddr("burnSink");
        payee = makeAddr("payee");

        identity = new MockIdentity();
        imd = new MockIMD();
        tree = _buildTree(1996);
        portraits = _deploy(identity, imd, tree[0], DEFAULT_PRICE);

        identity.mint(alice, 0);
        identity.mint(alice, 1999);
        imd.mint(alice, BALANCE);
        imd.mint(bob, BALANCE);
        _approve(alice, BALANCE);
        _approve(bob, BALANCE);
    }

    function _deploy(MockIdentity mockIdentity, MockIMD mockIMD, bytes32 root, uint256 initialPrice)
        internal
        returns (SeatPortraits)
    {
        return new SeatPortraits(
            address(mockIdentity),
            address(mockIMD),
            burnSink,
            payee,
            root,
            ART_BASE,
            EXTERNAL_BASE,
            "Seat Keepers",
            "KEEPER",
            initialPrice
        );
    }

    function _approve(address actor, uint256 amount) internal {
        vm.prank(actor);
        imd.approve(address(portraits), amount);
    }

    function _transferSeat(uint256 seatId, address from, address to) internal {
        vm.prank(from);
        identity.transferFrom(from, to, seatId);
    }

    function _mintFirst(uint256 seatId, address keeper) internal returns (uint256 tokenId) {
        (bytes32 jpg, bytes32 webp) = _hashesFor(seatId);
        bytes32[] memory proof = _proofFor(tree, seatId);
        vm.prank(keeper);
        tokenId = portraits.mint(seatId, jpg, webp, proof, ACK);
        _assertNoCustody(portraits, imd);
    }

    function _mintAgain(uint256 seatId, address keeper) internal returns (uint256 tokenId) {
        vm.prank(keeper);
        tokenId = portraits.mint(seatId, bytes32(0), bytes32(0), new bytes32[](0), ACK);
        _assertNoCustody(portraits, imd);
    }

    function _assertNoCustody(SeatPortraits collection, MockIMD token) internal view {
        assertEq(token.balanceOf(address(collection)), 0, "IMD held by collection");
        assertEq(address(collection).balance, 0, "ETH held by collection");
    }
}
