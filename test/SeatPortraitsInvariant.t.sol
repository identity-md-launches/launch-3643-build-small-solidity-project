// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {SeatPortraits} from "../src/SeatPortraits.sol";
import {SeatArtFixture, SeatPortraitsFixture} from "./SeatPortraitsFixture.sol";
import {MockIdentity} from "./mocks/SeatPortraitMocks.sol";

contract SeatPortraitsHandler is Test, SeatArtFixture {
    SeatPortraits private immutable _portraits;
    MockIdentity private immutable _identity;
    bytes32[15] private _tree;
    address[4] private _keepers;
    uint256[] private _liveTokens;

    uint256 public successfulMints;

    constructor(SeatPortraits portraits, MockIdentity identity, bytes32[15] memory tree, address[4] memory keepers) {
        _portraits = portraits;
        _identity = identity;
        _tree = tree;
        _keepers = keepers;
    }

    function mintAsNewHolder(uint256 seatSeed, uint256 keeperSeed) external {
        uint256 seatId = _bound(seatSeed, 0, 1) == 0 ? 0 : 1999;
        address keeper = _keepers[_bound(keeperSeed, 0, _keepers.length - 1)];
        if (_portraits.hasMinted(seatId, keeper)) return;

        address current = _identity.ownerOf(seatId);
        if (current != keeper) {
            vm.prank(current);
            _identity.transferFrom(current, keeper, seatId);
        }

        bytes32 jpg;
        bytes32 webp;
        bytes32[] memory proof = new bytes32[](0);
        if (!_portraits.isProven(seatId)) {
            (jpg, webp) = _hashesFor(seatId);
            proof = _proofFor(_tree, seatId);
        }

        vm.prank(keeper);
        _liveTokens.push(_portraits.mint(seatId, jpg, webp, proof, ACK));
        ++successfulMints;
    }

    function burnAsPrintOwner(uint256 tokenSeed) external {
        if (_liveTokens.length == 0) return;

        uint256 index = _bound(tokenSeed, 0, _liveTokens.length - 1);
        uint256 tokenId = _liveTokens[index];
        address keeper = _portraits.ownerOf(tokenId);
        vm.prank(keeper);
        _portraits.burn(tokenId);
        _liveTokens[index] = _liveTokens[_liveTokens.length - 1];
        _liveTokens.pop();
    }

    function lowerPrice(uint256 priceSeed) external {
        uint256 oldPrice = _portraits.price();
        if (oldPrice != 0) _portraits.lowerPrice(_bound(priceSeed, 0, oldPrice - 1));
    }

    function livePrints() external view returns (uint256) {
        return _liveTokens.length;
    }
}

contract SeatPortraitsInvariantTest is SeatPortraitsFixture {
    SeatPortraitsHandler private _handler;

    function setUp() public override {
        super.setUp();
        address carol = makeAddr("carol");
        address dan = makeAddr("dan");
        imd.mint(carol, BALANCE);
        imd.mint(dan, BALANCE);
        _approve(carol, BALANCE);
        _approve(dan, BALANCE);

        _handler = new SeatPortraitsHandler(portraits, identity, tree, [alice, bob, carol, dan]);
        portraits.transferOwnership(address(_handler));

        bytes4[] memory selectors = new bytes4[](3);
        selectors[0] = SeatPortraitsHandler.mintAsNewHolder.selector;
        selectors[1] = SeatPortraitsHandler.burnAsPrintOwner.selector;
        selectors[2] = SeatPortraitsHandler.lowerPrice.selector;
        targetContract(address(_handler));
        targetSelector(FuzzSelector({addr: address(_handler), selectors: selectors}));
    }

    function invariant_NoIMDOrETHHeldAndSupplyMatchesHistory() public view {
        _assertNoCustody(portraits, imd);
        assertEq(portraits.totalSupply(), _handler.livePrints());
        assertEq(portraits.keeperCount(0) + portraits.keeperCount(1999), _handler.successfulMints());
    }
}
