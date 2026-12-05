// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {ERC721} from "solady/tokens/ERC721.sol";
import {SeatPortraits} from "../src/SeatPortraits.sol";
import {SeatArtFixture, SeatPortraitsFixture} from "./SeatPortraitsFixture.sol";
import {MockIdentity, MockIMD} from "./mocks/SeatPortraitMocks.sol";

contract SeatPortraitsHandler is Test, SeatArtFixture {
    struct Print {
        uint256 seatId;
        address keeper;
        uint256 keeperIndex;
        bool live;
    }

    SeatPortraits private immutable _portraits;
    MockIdentity private immutable _identity;
    bytes32[15] private _tree;
    address[4] private _keepers;
    uint256[] private _liveTokens;
    mapping(uint256 => address[]) private _history;
    mapping(uint256 => mapping(address => bool)) private _minted;
    mapping(uint256 => Print) private _prints;
    mapping(address => uint256) private _spent;
    uint256 private _price;
    uint256 private _burned;
    uint256 private _paid;
    uint256 private _mintCount;

    constructor(
        SeatPortraits portraits,
        MockIdentity identity,
        bytes32[15] memory tree,
        address[4] memory keepers,
        uint256 price
    ) {
        _portraits = portraits;
        _identity = identity;
        _tree = tree;
        _keepers = keepers;
        _price = price;
    }

    function mintAsNewHolder(uint256 seatSeed, uint256 keeperSeed) external {
        uint256 seatId = _bound(seatSeed, 0, 1) == 0 ? 0 : 1999;
        address keeper = _keepers[_bound(keeperSeed, 0, _keepers.length - 1)];

        address current = _identity.ownerOf(seatId);
        if (current != keeper) {
            vm.prank(current);
            _identity.transferFrom(current, keeper, seatId);
        }

        bytes32 jpg;
        bytes32 webp;
        bytes32[] memory proof = new bytes32[](0);
        if (_history[seatId].length == 0) {
            (jpg, webp) = _hashesFor(seatId);
            proof = _proofFor(_tree, seatId);
        }

        if (_minted[seatId][keeper]) {
            vm.prank(keeper);
            vm.expectRevert(SeatPortraits.AlreadyMinted.selector);
            _portraits.mint(seatId, jpg, webp, proof, ACK);
            return;
        }

        uint256 tokenId = ++_mintCount;
        vm.prank(keeper);
        assertEq(_portraits.mint(seatId, jpg, webp, proof, ACK), tokenId);

        _history[seatId].push(keeper);
        _minted[seatId][keeper] = true;
        _prints[tokenId] = Print(seatId, keeper, _history[seatId].length, true);
        _liveTokens.push(tokenId);
        _spent[keeper] += _price;
        _burned += _price / 2;
        _paid += _price - _price / 2;
    }

    function burnAsPrintOwner(uint256 tokenSeed) external {
        if (_liveTokens.length == 0) return;

        uint256 index = _bound(tokenSeed, 0, _liveTokens.length - 1);
        uint256 tokenId = _liveTokens[index];
        vm.prank(_prints[tokenId].keeper);
        _portraits.burn(tokenId);
        _prints[tokenId].live = false;
        _liveTokens[index] = _liveTokens[_liveTokens.length - 1];
        _liveTokens.pop();
    }

    function lowerPrice(uint256 priceSeed) external {
        if (_price == 0) return;
        _price = _bound(priceSeed, 0, _price - 1);
        _portraits.lowerPrice(_price);
    }

    function assertHistory() external view {
        assertEq(_portraits.totalSupply(), _liveTokens.length);
        _assertSeatHistory(0);
        _assertSeatHistory(1999);

        for (uint256 tokenId = 1; tokenId <= _mintCount; ++tokenId) {
            Print memory print = _prints[tokenId];
            if (print.live) {
                assertEq(_portraits.ownerOf(tokenId), print.keeper);
                assertEq(_portraits.seatOf(tokenId), print.seatId);
                assertEq(_portraits.keeperIndexOf(tokenId), print.keeperIndex);
                assertTrue(_portraits.locked(tokenId));
            } else {
                (bool exists, bytes memory reason) =
                    address(_portraits).staticcall(abi.encodeCall(ERC721.ownerOf, (tokenId)));
                assertFalse(exists, "burned token still has an owner");
                assertEq(reason, abi.encodeWithSelector(ERC721.TokenDoesNotExist.selector));
            }
        }
    }

    function assertPayments(MockIMD imd, address burnSink, address payee, uint256 startingBalance) external view {
        assertEq(_portraits.price(), _price);
        assertEq(imd.balanceOf(burnSink), _burned);
        assertEq(imd.balanceOf(payee), _paid);
        for (uint256 i; i < _keepers.length; ++i) {
            address keeper = _keepers[i];
            assertEq(imd.balanceOf(keeper), startingBalance - _spent[keeper]);
            assertEq(imd.allowance(keeper, address(_portraits)), startingBalance - _spent[keeper]);
        }
    }

    function _assertSeatHistory(uint256 seatId) private view {
        assertEq(_portraits.isProven(seatId), _history[seatId].length != 0);
        assertEq(_portraits.keeperCount(seatId), _history[seatId].length);
        assertEq(_portraits.keepersOf(seatId), _history[seatId]);

        for (uint256 i; i < _keepers.length; ++i) {
            address keeper = _keepers[i];
            assertEq(_portraits.hasMinted(seatId, keeper), _minted[seatId][keeper]);
        }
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

        _handler = new SeatPortraitsHandler(portraits, identity, tree, [alice, bob, carol, dan], DEFAULT_PRICE);
        portraits.transferOwnership(address(_handler));

        bytes4[] memory selectors = new bytes4[](3);
        selectors[0] = SeatPortraitsHandler.mintAsNewHolder.selector;
        selectors[1] = SeatPortraitsHandler.burnAsPrintOwner.selector;
        selectors[2] = SeatPortraitsHandler.lowerPrice.selector;
        targetContract(address(_handler));
        targetSelector(FuzzSelector({addr: address(_handler), selectors: selectors}));
    }

    /// forge-config: default.invariant.runs = 256
    /// forge-config: default.invariant.depth = 64
    function invariant_NoIMDOrETHHeldAndSupplyMatchesHistory() public view {
        _assertNoCustody(portraits, imd);
        _handler.assertHistory();
        _handler.assertPayments(imd, burnSink, payee, BALANCE);
    }
}
