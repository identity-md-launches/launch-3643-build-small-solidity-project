// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {SeatPortraitsFixture} from "./SeatPortraitsFixture.sol";

contract SeatPortraitsGasTest is SeatPortraitsFixture {
    function setUp() public override {
        super.setUp();
        _mintFirst(1999, alice);
        _transferSeat(1999, alice, bob);
        identity.mint(bob, 1998);
    }

    function testGasFirstMint() public {
        (bytes32 jpg, bytes32 webp) = _hashesFor(1998);
        bytes32[] memory proof = _proofFor(tree, 1998);
        vm.prank(bob);
        uint256 gasBefore = gasleft();
        portraits.mint(1998, jpg, webp, proof, ACK);
        emit log_named_uint("first mint", gasBefore - gasleft());
        _assertNoCustody(portraits, imd);
    }

    function testGasAlreadyProvenMint() public {
        bytes32[] memory proof = new bytes32[](0);
        vm.prank(bob);
        uint256 gasBefore = gasleft();
        portraits.mint(1999, bytes32(0), bytes32(0), proof, ACK);
        emit log_named_uint("already-proven mint", gasBefore - gasleft());
        _assertNoCustody(portraits, imd);
    }

    function testGasTokenURI() public {
        uint256 gasBefore = gasleft();
        portraits.tokenURI(1);
        emit log_named_uint("tokenURI", gasBefore - gasleft());
    }
}
