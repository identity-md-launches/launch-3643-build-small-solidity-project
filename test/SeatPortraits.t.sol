// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Ownable} from "solady/auth/Ownable.sol";
import {ERC721} from "solady/tokens/ERC721.sol";
import {Base64} from "solady/utils/Base64.sol";
import {LibString} from "solady/utils/LibString.sol";
import {SafeTransferLib} from "solady/utils/SafeTransferLib.sol";
import {IERC5192, SeatPortraits} from "../src/SeatPortraits.sol";
import {SeatPortraitsFixture} from "./SeatPortraitsFixture.sol";
import {MockIdentity, MockIMD} from "./mocks/SeatPortraitMocks.sol";

contract ContractKeeper {
    function mintPortrait(SeatPortraits collection, MockIMD imd, bytes32 jpg, bytes32 webp, bytes32[] calldata proof)
        external
        returns (uint256)
    {
        imd.approve(address(collection), collection.price());
        return collection.mint(0, jpg, webp, proof, keccak256(bytes(collection.DISCLAIMER())));
    }
}

interface IPayHook {
    function onPay() external;
}

// The real IMD has no transfer hooks. This one calls back into a contract payer so the suite can see
// whether mint has settled its own state before it touches the payment token.
contract HookIMD {
    mapping(address => uint256) public balanceOf;
    mapping(address => mapping(address => uint256)) public allowance;

    function mint(address to, uint256 amount) external {
        balanceOf[to] += amount;
    }

    function approve(address spender, uint256 amount) external returns (bool) {
        allowance[msg.sender][spender] = amount;
        return true;
    }

    function transferFrom(address from, address to, uint256 amount) external returns (bool) {
        if (from.code.length != 0) IPayHook(from).onPay();
        allowance[from][msg.sender] -= amount;
        balanceOf[from] -= amount;
        balanceOf[to] += amount;
        return true;
    }
}

// A seat holder that repeats its own mint call from inside each payment hook of that mint.
contract ReentrantKeeper is IPayHook {
    SeatPortraits private immutable collection;
    bytes private mintCall;
    bool private reentering;
    uint256 public attempts;
    uint256 public successes;
    uint256 public alreadyMintedReverts;

    constructor(SeatPortraits collection_, HookIMD token) {
        collection = collection_;
        token.approve(address(collection_), type(uint256).max);
    }

    function mintPortrait(bytes calldata mintCall_) external returns (uint256) {
        mintCall = mintCall_;
        (bool ok, bytes memory result) = address(collection).call(mintCall_);
        if (!ok) {
            assembly {
                revert(add(result, 0x20), mload(result))
            }
        }
        return abi.decode(result, (uint256));
    }

    function onPay() external {
        // The hooks of the nested mint itself must not recurse again.
        if (reentering) return;
        reentering = true;
        ++attempts;
        (bool ok, bytes memory result) = address(collection).call(mintCall);
        if (ok) ++successes;
        else if (bytes4(result) == SeatPortraits.AlreadyMinted.selector) ++alreadyMintedReverts;
        reentering = false;
    }
}

contract SeatPortraitsTest is SeatPortraitsFixture {
    function testHolderCanMintAndBothEventsAndPaymentsAreExact() public {
        assertEq(portraits.totalSupply(), 0);
        assertFalse(portraits.isProven(0));

        vm.expectEmit(false, false, false, true, address(portraits));
        emit IERC5192.Locked(1);
        vm.expectEmit(true, true, true, true, address(portraits));
        emit SeatPortraits.Kept(0, alice, 1, 1, DEFAULT_PRICE, 1e18);
        uint256 tokenId = _mintFirst(0, alice);

        assertEq(tokenId, 1);
        assertEq(portraits.totalSupply(), 1);
        assertEq(portraits.ownerOf(tokenId), alice);
        assertEq(portraits.balanceOf(alice), 1);
        assertTrue(portraits.locked(tokenId));
        assertEq(portraits.seatOf(tokenId), 0);
        assertEq(portraits.keeperIndexOf(tokenId), 1);
        assertTrue(portraits.hasMinted(0, alice));
        assertEq(portraits.keeperCount(0), 1);
        assertEq(portraits.keepersOf(0)[0], alice);
        assertTrue(portraits.isProven(0));
        (bytes32 jpg, bytes32 webp) = portraits.hashesOf(0);
        (bytes32 expectedJpg, bytes32 expectedWebp) = _hashesFor(0);
        assertEq(jpg, expectedJpg);
        assertEq(webp, expectedWebp);
        assertEq(imd.balanceOf(burnSink), 1e18);
        assertEq(imd.balanceOf(payee), 1e18);
        assertEq(imd.balanceOf(alice), BALANCE - DEFAULT_PRICE);
        assertEq(imd.allowance(alice, address(portraits)), BALANCE - DEFAULT_PRICE);
    }

    function testContractSeatHolderCanMintWithoutReceiverHook() public {
        ContractKeeper keeper = new ContractKeeper();
        _transferSeat(0, alice, address(keeper));
        imd.mint(address(keeper), DEFAULT_PRICE);
        (bytes32 jpg, bytes32 webp) = _hashesFor(0);
        uint256 tokenId = keeper.mintPortrait(portraits, imd, jpg, webp, _proofFor(tree, 0));
        assertEq(portraits.ownerOf(tokenId), address(keeper));
        _assertNoCustody(portraits, imd);
    }

    function testNonHolderCannotMintEvenWithValidProof() public {
        _expectMintFailure(SeatPortraits.NotSeatHolder.selector, 0, bob);
        _assertUnusedSeat(0);
    }

    function testApprovedIdentityOperatorCannotMint() public {
        vm.startPrank(alice);
        identity.approve(bob, 0);
        identity.setApprovalForAll(bob, true);
        vm.stopPrank();

        _expectMintFailure(SeatPortraits.NotSeatHolder.selector, 0, bob);
        _assertUnusedSeat(0);
    }

    function testUnmintedIdentitySeatRevertsEvenWithValidProof() public {
        _expectMintFailure(SeatPortraits.NotSeatHolder.selector, 1, alice);
        _assertUnusedSeat(1);
    }

    function testMalformedIdentityOwnerResponseCannotAuthorizeMint() public {
        bytes memory ownerQuery = abi.encodeCall(ERC721.ownerOf, (0));
        vm.mockCall(address(identity), ownerQuery, abi.encodePacked(alice));
        _expectMintFailure(SeatPortraits.NotSeatHolder.selector, 0, alice);

        uint256 dirtyOwner = (uint256(1) << 160) | uint160(alice);
        vm.mockCall(address(identity), ownerQuery, abi.encode(dirtyOwner));
        _expectMintFailure(SeatPortraits.NotSeatHolder.selector, 0, alice);

        _assertUnusedSeat(0);
    }

    function testSameWalletCannotMintTwice() public {
        _mintFirst(0, alice);
        vm.expectRevert(SeatPortraits.AlreadyMinted.selector);
        _mintAgain(0, alice);
        assertEq(portraits.keeperCount(0), 1);
        assertEq(portraits.totalSupply(), 1);
    }

    function testNewSeatHolderMintsKeeperTwoAtSamePrice() public {
        uint256 first = _mintFirst(1999, alice);
        _transferSeat(1999, alice, bob);

        vm.expectEmit(true, true, true, true, address(portraits));
        emit SeatPortraits.Kept(1999, bob, 2, 2, DEFAULT_PRICE, 1e18);
        uint256 second = _mintAgain(1999, bob);

        assertEq(portraits.ownerOf(first), alice);
        assertEq(portraits.ownerOf(second), bob);
        assertEq(portraits.seatOf(second), 1999);
        assertEq(portraits.keeperIndexOf(first), 1);
        assertEq(portraits.keeperIndexOf(second), 2);
        assertEq(portraits.totalSupply(), 2);
        assertEq(portraits.keeperCount(1999), 2);
        address[] memory keepers = portraits.keepersOf(1999);
        assertEq(keepers[0], alice);
        assertEq(keepers[1], bob);
        assertEq(imd.balanceOf(bob), BALANCE - DEFAULT_PRICE);
        assertEq(imd.balanceOf(burnSink), DEFAULT_PRICE);
        assertEq(imd.balanceOf(payee), DEFAULT_PRICE);

        _transferSeat(1999, bob, alice);
        vm.expectRevert(SeatPortraits.AlreadyMinted.selector);
        _mintAgain(1999, alice);
    }

    function testOneWalletCanMintDifferentSeats() public {
        _mintFirst(0, alice);
        uint256 second = _mintFirst(1999, alice);
        assertEq(portraits.keeperIndexOf(second), 1);
        assertEq(portraits.balanceOf(alice), 2);
    }

    function testInvalidArtProofsLeaveSeatUnproven() public {
        (bytes32 jpg, bytes32 webp) = _hashesFor(0);
        bytes32[] memory proof = _proofFor(tree, 0);
        vm.startPrank(alice);
        vm.expectRevert(SeatPortraits.InvalidArtProof.selector);
        portraits.mint(0, jpg ^ bytes32(uint256(1)), webp, proof, ACK);
        vm.expectRevert(SeatPortraits.InvalidArtProof.selector);
        portraits.mint(0, jpg, webp ^ bytes32(uint256(1)), proof, ACK);
        vm.expectRevert(SeatPortraits.InvalidArtProof.selector);
        portraits.mint(1999, jpg, webp, proof, ACK);
        vm.expectRevert(SeatPortraits.InvalidArtProof.selector);
        portraits.mint(0, jpg, webp, new bytes32[](0), ACK);
        proof[0] = proof[0] ^ bytes32(uint256(1));
        vm.expectRevert(SeatPortraits.InvalidArtProof.selector);
        portraits.mint(0, jpg, webp, proof, ACK);
        vm.stopPrank();

        _assertUnusedSeat(0);
        _assertUnusedSeat(1999);
    }

    function testAlreadyProvenSeatRejectsEitherHashOrAnyProof() public {
        _mintFirst(0, alice);
        _transferSeat(0, alice, bob);
        (bytes32 jpg, bytes32 webp) = _hashesFor(0);
        vm.startPrank(bob);
        vm.expectRevert(SeatPortraits.UnexpectedArtProof.selector);
        portraits.mint(0, jpg, bytes32(0), new bytes32[](0), ACK);
        vm.expectRevert(SeatPortraits.UnexpectedArtProof.selector);
        portraits.mint(0, bytes32(0), webp, new bytes32[](0), ACK);
        vm.expectRevert(SeatPortraits.UnexpectedArtProof.selector);
        portraits.mint(0, bytes32(0), bytes32(0), new bytes32[](1), ACK);
        vm.stopPrank();

        assertFalse(portraits.hasMinted(0, bob));
        assertEq(portraits.keeperCount(0), 1);
        (bytes32 storedJpg, bytes32 storedWebp) = portraits.hashesOf(0);
        assertEq(storedJpg, jpg);
        assertEq(storedWebp, webp);
        assertEq(imd.balanceOf(bob), BALANCE);
    }

    function testWrongAcknowledgementReverts() public {
        (bytes32 jpg, bytes32 webp) = _hashesFor(0);
        bytes32[] memory proof = _proofFor(tree, 0);
        vm.prank(alice);
        vm.expectRevert(SeatPortraits.InvalidAcknowledgement.selector);
        portraits.mint(0, jpg, webp, proof, bytes32(0));
        _assertUnusedSeat(0);
    }

    function testOddPriceGivesExtraWeiToPayee() public {
        uint256 oddPrice = DEFAULT_PRICE - 1;
        portraits.lowerPrice(oddPrice);
        _approve(alice, oddPrice);
        _mintFirst(0, alice);
        assertEq(imd.balanceOf(burnSink), 1e18 - 1);
        assertEq(imd.balanceOf(payee), 1e18);
        assertEq(imd.balanceOf(alice), BALANCE - oddPrice);
        assertEq(imd.allowance(alice, address(portraits)), 0);
    }

    function testOneWeiPriceSendsBothPaymentsDirectlyFromMinter() public {
        portraits.lowerPrice(1);
        _approve(alice, 1);

        vm.expectEmit(true, true, false, true, address(imd));
        emit MockIMD.Transfer(alice, burnSink, 0);
        vm.expectEmit(true, true, false, true, address(imd));
        emit MockIMD.Transfer(alice, payee, 1);
        _mintFirst(0, alice);

        assertEq(imd.balanceOf(alice), BALANCE - 1);
        assertEq(imd.allowance(alice, address(portraits)), 0);
        assertEq(imd.balanceOf(burnSink), 0);
        assertEq(imd.balanceOf(payee), 1);
    }

    function testShortAllowanceRollsBackBothPaymentsAndMint() public {
        _approve(alice, DEFAULT_PRICE / 2);
        _expectMintFailure(SafeTransferLib.TransferFromFailed.selector, 0, alice);
        _assertUnusedSeat(0);
        assertEq(imd.balanceOf(alice), BALANCE);
        assertEq(imd.allowance(alice, address(portraits)), DEFAULT_PRICE / 2);
        assertEq(imd.balanceOf(burnSink), 0);
        assertEq(imd.balanceOf(payee), 0);

        _approve(alice, DEFAULT_PRICE);
        assertEq(_mintFirst(0, alice), 1);
    }

    function testShortBalanceRollsBackBothPaymentsAndMint() public {
        vm.prank(alice);
        imd.transfer(bob, BALANCE - DEFAULT_PRICE / 2);
        _expectMintFailure(SafeTransferLib.TransferFromFailed.selector, 0, alice);
        _assertUnusedSeat(0);
        assertEq(imd.balanceOf(alice), DEFAULT_PRICE / 2);
        assertEq(imd.allowance(alice, address(portraits)), BALANCE);
        assertEq(imd.balanceOf(burnSink), 0);
        assertEq(imd.balanceOf(payee), 0);
    }

    function testFalseERC20ReturnRollsBackBothPaymentsAndMint() public {
        vm.mockCall(
            address(imd), abi.encodeCall(MockIMD.transferFrom, (alice, payee, DEFAULT_PRICE / 2)), abi.encode(false)
        );
        _expectMintFailure(SafeTransferLib.TransferFromFailed.selector, 0, alice);
        _assertUnusedSeat(0);
        assertEq(imd.balanceOf(alice), BALANCE);
        assertEq(imd.allowance(alice, address(portraits)), BALANCE);
        assertEq(imd.balanceOf(burnSink), 0);
        assertEq(imd.balanceOf(payee), 0);
    }

    function testLaterMintWithShortAllowancePreservesFirstPrintAndCanBeRetried() public {
        uint256 first = _mintFirst(0, alice);
        _transferSeat(0, alice, bob);
        _approve(bob, DEFAULT_PRICE - 1);

        vm.expectRevert(SafeTransferLib.TransferFromFailed.selector);
        _mintAgain(0, bob);

        assertEq(portraits.totalSupply(), 1);
        assertEq(portraits.ownerOf(first), alice);
        assertEq(portraits.balanceOf(bob), 0);
        assertFalse(portraits.hasMinted(0, bob));
        assertEq(portraits.keepersOf(0).length, 1);
        assertEq(portraits.keepersOf(0)[0], alice);
        (bytes32 jpg, bytes32 webp) = portraits.hashesOf(0);
        (bytes32 expectedJpg, bytes32 expectedWebp) = _hashesFor(0);
        assertEq(jpg, expectedJpg);
        assertEq(webp, expectedWebp);
        _assertMissingToken(2);
        assertEq(imd.allowance(bob, address(portraits)), DEFAULT_PRICE - 1);
        assertEq(imd.balanceOf(bob), BALANCE);
        assertEq(imd.balanceOf(burnSink), DEFAULT_PRICE / 2);
        assertEq(imd.balanceOf(payee), DEFAULT_PRICE / 2);
        _assertNoCustody(portraits, imd);

        _approve(bob, DEFAULT_PRICE);
        uint256 second = _mintAgain(0, bob);
        assertEq(second, 2);
        assertEq(portraits.keeperIndexOf(second), 2);
    }

    function testOwnerCanOnlyLowerPriceAndMayLowerToZero() public {
        vm.prank(alice);
        vm.expectRevert(Ownable.Unauthorized.selector);
        portraits.lowerPrice(1);
        vm.expectRevert(SeatPortraits.PriceMustDecrease.selector);
        portraits.lowerPrice(DEFAULT_PRICE);
        vm.expectRevert(SeatPortraits.PriceMustDecrease.selector);
        portraits.lowerPrice(DEFAULT_PRICE + 1);

        vm.expectEmit(false, false, false, true, address(portraits));
        emit SeatPortraits.PriceLowered(DEFAULT_PRICE, 0);
        portraits.lowerPrice(0);
        assertEq(portraits.price(), 0);
        vm.expectRevert(SeatPortraits.PriceMustDecrease.selector);
        portraits.lowerPrice(0);

        _approve(alice, 0);
        _mintFirst(0, alice);
        assertEq(imd.balanceOf(alice), BALANCE);
        assertEq(imd.balanceOf(burnSink), 0);
        assertEq(imd.balanceOf(payee), 0);
    }

    function testOwnershipTransferAndRenounce() public {
        vm.prank(bob);
        vm.expectRevert(Ownable.Unauthorized.selector);
        portraits.transferOwnership(bob);
        vm.expectRevert(Ownable.NewOwnerIsZeroAddress.selector);
        portraits.transferOwnership(address(0));

        portraits.transferOwnership(alice);
        assertEq(portraits.owner(), alice);
        vm.expectRevert(Ownable.Unauthorized.selector);
        portraits.lowerPrice(1);
        vm.expectRevert(Ownable.Unauthorized.selector);
        portraits.renounceOwnership();

        vm.startPrank(alice);
        portraits.lowerPrice(1);
        portraits.renounceOwnership();
        assertEq(portraits.owner(), address(0));
        vm.expectRevert(Ownable.Unauthorized.selector);
        portraits.lowerPrice(0);
        vm.stopPrank();

        vm.expectRevert(Ownable.Unauthorized.selector);
        portraits.lowerPrice(0);
        assertEq(portraits.price(), 1);
    }

    function testSoladyHandoverEntryPointsAreDisabled() public {
        vm.expectRevert(SeatPortraits.OwnershipHandoverDisabled.selector);
        portraits.requestOwnershipHandover();
        vm.expectRevert(SeatPortraits.OwnershipHandoverDisabled.selector);
        portraits.cancelOwnershipHandover();
        vm.expectRevert(SeatPortraits.OwnershipHandoverDisabled.selector);
        portraits.completeOwnershipHandover(alice);
        assertEq(portraits.owner(), address(this));
    }

    function testEtherCannotBeSentWithMintOrOwnershipCalls() public {
        vm.deal(address(this), 1 ether);
        vm.expectRevert(SeatPortraits.UnexpectedETH.selector);
        portraits.transferOwnership{value: 1}(alice);
        vm.expectRevert(SeatPortraits.UnexpectedETH.selector);
        portraits.renounceOwnership{value: 1}();
        (bool accepted,) = address(portraits).call{value: 1}("");
        assertFalse(accepted);

        (bytes32 jpg, bytes32 webp) = _hashesFor(0);
        bytes memory data = abi.encodeCall(SeatPortraits.mint, (0, jpg, webp, _proofFor(tree, 0), ACK));
        vm.deal(alice, 1 ether);
        vm.prank(alice);
        (accepted,) = address(portraits).call{value: 1}(data);
        assertFalse(accepted);
        _assertUnusedSeat(0);
    }

    function testInterfaceSupport() public view {
        assertTrue(portraits.supportsInterface(0x01ffc9a7)); // ERC-165
        assertTrue(portraits.supportsInterface(0x80ac58cd)); // ERC-721
        assertTrue(portraits.supportsInterface(0x5b5e139f)); // ERC-721 metadata
        assertTrue(portraits.supportsInterface(0xb45a3c0e)); // ERC-5192
        assertFalse(portraits.supportsInterface(0xffffffff));
    }

    function testAllTransferAndApprovalPathsRevert() public {
        uint256 tokenId = _mintFirst(0, alice);
        vm.startPrank(alice);
        vm.expectRevert(SeatPortraits.Soulbound.selector);
        portraits.transferFrom(alice, bob, tokenId);
        vm.expectRevert(SeatPortraits.Soulbound.selector);
        portraits.safeTransferFrom(alice, bob, tokenId);
        vm.expectRevert(SeatPortraits.Soulbound.selector);
        portraits.safeTransferFrom(alice, bob, tokenId, hex"1234");
        vm.expectRevert(SeatPortraits.Soulbound.selector);
        portraits.approve(bob, tokenId);
        vm.expectRevert(SeatPortraits.Soulbound.selector);
        portraits.setApprovalForAll(bob, true);
        vm.stopPrank();
        assertEq(portraits.ownerOf(tokenId), alice);
        assertEq(portraits.getApproved(tokenId), address(0));
        assertFalse(portraits.isApprovedForAll(alice, bob));
        assertTrue(portraits.locked(tokenId));
    }

    function testBurnPreservesHistoryAndOnlyPrintOwnerCanBurn() public {
        uint256 tokenId = _mintFirst(0, alice);
        _transferSeat(0, alice, bob);
        vm.prank(bob);
        vm.expectRevert(SeatPortraits.NotTokenOwner.selector);
        portraits.burn(tokenId);
        vm.expectRevert(SeatPortraits.NotTokenOwner.selector);
        portraits.burn(tokenId);

        vm.expectEmit(true, true, true, true, address(portraits));
        emit ERC721.Transfer(alice, address(0), tokenId);
        vm.prank(alice);
        portraits.burn(tokenId);

        assertEq(portraits.totalSupply(), 0);
        assertEq(portraits.balanceOf(alice), 0);
        assertTrue(portraits.isProven(0));
        assertTrue(portraits.hasMinted(0, alice));
        assertEq(portraits.keepersOf(0)[0], alice);
        _assertMissingToken(tokenId);
        vm.prank(alice);
        vm.expectRevert(ERC721.TokenDoesNotExist.selector);
        portraits.burn(tokenId);

        uint256 second = _mintAgain(0, bob);
        assertEq(second, 2);
        assertEq(portraits.keeperIndexOf(second), 2);
        assertEq(portraits.totalSupply(), 1);

        _transferSeat(0, bob, alice);
        vm.expectRevert(SeatPortraits.AlreadyMinted.selector);
        _mintAgain(0, alice);
    }

    function testTokenViewsRejectUnmintedToken() public {
        _assertMissingToken(1);
    }

    function testTokenURIContainsExactJSONAndHashes() public {
        uint256 tokenId = _mintFirst(0, alice);
        string memory json = _decodeTokenURI(tokenId);
        assertEq(vm.parseJsonString(json, ".name"), "Seat 0 portrait, keeper 1");
        assertEq(vm.parseJsonString(json, ".description"), DISCLAIMER_TEXT);
        assertEq(portraits.DISCLAIMER(), DISCLAIMER_TEXT);
        assertEq(vm.parseJsonString(json, ".image"), "ar://abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQ/0.jpg");
        assertEq(vm.parseJsonString(json, ".image_small"), "ar://abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQ/0.webp");
        assertEq(
            vm.parseJsonString(json, ".image_sha256"),
            "0xddfe3af193656243b82a227a2759e03f099e52e4f74120ba3bfd340c0edc7c3d"
        );
        assertEq(
            vm.parseJsonString(json, ".image_small_sha256"),
            "0x227ff3bad664d9460ad85f9f34cb56550880481f09882fd3830835797028acbf"
        );
        assertEq(vm.parseJsonString(json, ".external_url"), "https://portraits.example/seats/0");
        assertEq(vm.parseJsonString(json, ".attributes[0].trait_type"), "Seat");
        assertEq(vm.parseJsonUint(json, ".attributes[0].value"), 0);
        assertEq(vm.parseJsonString(json, ".attributes[1].trait_type"), "Keeper");
        assertEq(vm.parseJsonUint(json, ".attributes[1].value"), 1);

        _transferSeat(0, alice, bob);
        uint256 second = _mintAgain(0, bob);
        string memory secondJson = _decodeTokenURI(second);
        assertEq(vm.parseJsonString(secondJson, ".name"), "Seat 0 portrait, keeper 2");
        assertEq(vm.parseJsonUint(secondJson, ".attributes[1].value"), 2);
        assertEq(_decodeTokenURI(tokenId), json);
    }

    function testFuzzMintSplit(uint256 pricePaid, uint256 seatSeed, address keeper) public {
        vm.assume(keeper != address(0) && keeper != burnSink && keeper != payee && keeper != address(vm));
        uint256 seatId = _bound(seatSeed, 0, 1999);
        MockIdentity fuzzIdentity = new MockIdentity();
        MockIMD fuzzIMD = new MockIMD();
        bytes32[15] memory nodes = _buildTree(seatId);
        SeatPortraits collection = _deploy(fuzzIdentity, fuzzIMD, nodes[0], pricePaid == 0 ? 1 : pricePaid);
        if (pricePaid == 0) collection.lowerPrice(0);

        fuzzIdentity.mint(keeper, seatId);
        fuzzIMD.mint(keeper, pricePaid);
        (bytes32 jpg, bytes32 webp) = _hashesFor(seatId);
        vm.startPrank(keeper);
        fuzzIMD.approve(address(collection), pricePaid);
        uint256 tokenId = collection.mint(seatId, jpg, webp, _proofFor(nodes, seatId), ACK);
        vm.stopPrank();

        assertEq(collection.ownerOf(tokenId), keeper);
        assertEq(collection.seatOf(tokenId), seatId);
        assertTrue(collection.hasMinted(seatId, keeper));
        assertEq(fuzzIMD.balanceOf(burnSink), pricePaid / 2);
        assertEq(fuzzIMD.balanceOf(payee), pricePaid - pricePaid / 2);
        assertEq(fuzzIMD.balanceOf(keeper), 0);
        _assertNoCustody(collection, fuzzIMD);
    }

    function testFuzzOutOfRangeSeatReverts(uint256 seatSeed) public {
        uint256 seatId = _bound(seatSeed, 2000, type(uint256).max);
        identity.mint(alice, seatId);
        vm.prank(alice);
        vm.expectRevert(SeatPortraits.SeatOutOfRange.selector);
        portraits.mint(seatId, bytes32(0), bytes32(0), new bytes32[](0), ACK);
    }

    function testKeptReportsBurnedShareNotPayeeShareAtOddPrices() public {
        uint256 oddPrice = DEFAULT_PRICE - 1;
        portraits.lowerPrice(oddPrice);
        vm.expectEmit(true, true, true, true, address(portraits));
        emit SeatPortraits.Kept(0, alice, 1, 1, oddPrice, 1e18 - 1);
        _mintFirst(0, alice);

        portraits.lowerPrice(1);
        _transferSeat(0, alice, bob);
        vm.expectEmit(true, true, true, true, address(portraits));
        emit SeatPortraits.Kept(0, bob, 2, 2, 1, 0);
        _mintAgain(0, bob);
    }

    function testReentrantFirstMintFromPaymentHookCannotMintSameSeatTwice() public {
        (SeatPortraits collection, HookIMD token, ReentrantKeeper keeper) = _deployWithHookToken();
        _transferSeat(0, alice, address(keeper));
        (bytes32 jpg, bytes32 webp) = _hashesFor(0);

        uint256 tokenId =
            keeper.mintPortrait(abi.encodeCall(SeatPortraits.mint, (0, jpg, webp, _proofFor(tree, 0), ACK)));

        _assertReentryBlocked(collection, token, keeper, tokenId, 1);
    }

    function testReentrantLaterMintFromPaymentHookCannotMintSameSeatTwice() public {
        (SeatPortraits collection, HookIMD token, ReentrantKeeper keeper) = _deployWithHookToken();
        token.mint(alice, DEFAULT_PRICE);
        (bytes32 jpg, bytes32 webp) = _hashesFor(0);
        bytes32[] memory proof = _proofFor(tree, 0);
        vm.startPrank(alice);
        token.approve(address(collection), DEFAULT_PRICE);
        collection.mint(0, jpg, webp, proof, ACK);
        vm.stopPrank();
        _transferSeat(0, alice, address(keeper));

        uint256 tokenId =
            keeper.mintPortrait(abi.encodeCall(SeatPortraits.mint, (0, bytes32(0), bytes32(0), new bytes32[](0), ACK)));

        _assertReentryBlocked(collection, token, keeper, tokenId, 2);
        assertEq(collection.ownerOf(1), alice);
        assertEq(collection.keepersOf(0)[0], alice);
    }

    function _deployWithHookToken() private returns (SeatPortraits collection, HookIMD token, ReentrantKeeper keeper) {
        token = new HookIMD();
        // _deploy only uses the token's address.
        collection = _deploy(identity, MockIMD(address(token)), tree[0], DEFAULT_PRICE);
        keeper = new ReentrantKeeper(collection, token);
        // Enough for two prints, so a second one could only be stopped by the collection itself.
        token.mint(address(keeper), 2 * DEFAULT_PRICE);
    }

    // `mintsSoFar` is both the keeper's expected index on seat 0 and the expected supply.
    function _assertReentryBlocked(
        SeatPortraits collection,
        HookIMD token,
        ReentrantKeeper keeper,
        uint256 tokenId,
        uint256 mintsSoFar
    ) private {
        assertEq(keeper.attempts(), 2, "one re-entry per payment transfer");
        assertEq(keeper.successes(), 0, "re-entrant mint succeeded");
        assertEq(keeper.alreadyMintedReverts(), 2, "re-entry not stopped by AlreadyMinted");

        assertEq(tokenId, mintsSoFar);
        assertEq(collection.ownerOf(tokenId), address(keeper));
        assertEq(collection.balanceOf(address(keeper)), 1);
        assertEq(collection.keeperIndexOf(tokenId), mintsSoFar);
        assertEq(collection.keeperCount(0), mintsSoFar);
        address[] memory keepers = collection.keepersOf(0);
        assertEq(keepers.length, mintsSoFar);
        assertEq(keepers[mintsSoFar - 1], address(keeper));
        assertEq(collection.totalSupply(), mintsSoFar);
        vm.expectRevert(ERC721.TokenDoesNotExist.selector);
        collection.ownerOf(tokenId + 1);

        assertEq(token.balanceOf(address(keeper)), DEFAULT_PRICE, "keeper paid more than one price");
        assertEq(token.balanceOf(burnSink), mintsSoFar * (DEFAULT_PRICE / 2));
        assertEq(token.balanceOf(payee), mintsSoFar * (DEFAULT_PRICE / 2));
        _assertNoCustody(collection, MockIMD(address(token)));
    }

    function _expectMintFailure(bytes4 errorSelector, uint256 seatId, address keeper) private {
        (bytes32 jpg, bytes32 webp) = _hashesFor(seatId);
        bytes32[] memory proof = _proofFor(tree, seatId);
        vm.prank(keeper);
        vm.expectRevert(errorSelector);
        portraits.mint(seatId, jpg, webp, proof, ACK);
    }

    function _assertUnusedSeat(uint256 seatId) private {
        assertEq(portraits.totalSupply(), 0);
        assertFalse(portraits.isProven(seatId));
        assertFalse(portraits.hasMinted(seatId, alice));
        assertFalse(portraits.hasMinted(seatId, bob));
        assertEq(portraits.keeperCount(seatId), 0);
        assertEq(portraits.keepersOf(seatId).length, 0);
        (bytes32 jpg, bytes32 webp) = portraits.hashesOf(seatId);
        assertEq(jpg, bytes32(0));
        assertEq(webp, bytes32(0));
        vm.expectRevert(ERC721.TokenDoesNotExist.selector);
        portraits.ownerOf(1);
        _assertNoCustody(portraits, imd);
    }

    function _assertMissingToken(uint256 tokenId) private {
        vm.expectRevert(ERC721.TokenDoesNotExist.selector);
        portraits.ownerOf(tokenId);
        vm.expectRevert(ERC721.TokenDoesNotExist.selector);
        portraits.locked(tokenId);
        vm.expectRevert(ERC721.TokenDoesNotExist.selector);
        portraits.seatOf(tokenId);
        vm.expectRevert(ERC721.TokenDoesNotExist.selector);
        portraits.keeperIndexOf(tokenId);
        vm.expectRevert(ERC721.TokenDoesNotExist.selector);
        portraits.tokenURI(tokenId);
    }

    function _decodeTokenURI(uint256 tokenId) private view returns (string memory) {
        string memory prefix = "data:application/json;base64,";
        string memory uri = portraits.tokenURI(tokenId);
        assertTrue(LibString.startsWith(uri, prefix));
        return string(Base64.decode(LibString.slice(uri, bytes(prefix).length)));
    }
}
