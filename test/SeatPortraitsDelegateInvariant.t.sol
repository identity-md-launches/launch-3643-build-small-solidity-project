// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

// Registry used here: the delegate.xyz DelegateRegistry v2.0 source, with local formatting (CC0-1.0)
// from github.com/delegatexyz/delegate-registry at commit acc2674c185e8588d924a88ba91be38d79ad9e6d into
// test/delegate-registry/, deployed and its runtime code vm.etch-ed to SeatPortraits.DELEGATE_REGISTRY.

import {Test} from "forge-std/Test.sol";
import {SeatPortraits} from "../src/SeatPortraits.sol";
import {SeatArtFixture, SeatPortraitsFixture} from "./SeatPortraitsFixture.sol";
import {MockIdentity, MockIMD} from "./mocks/SeatPortraitMocks.sol";
import {DelegateRegistry} from "./delegate-registry/DelegateRegistry.sol";
import {IDelegateRegistry as IDelegateRegistryV2} from "./delegate-registry/IDelegateRegistry.sol";

contract DelegateMintHandler is Test, SeatArtFixture {
    uint256 internal constant NSEATS = 4;
    uint256 internal constant NWALLETS = 5;

    SeatPortraits public immutable portraits;
    MockIdentity public immutable identity;
    MockIMD public immutable imd;
    IDelegateRegistryV2 public immutable registry;
    address public immutable owner;
    bytes32[15] internal _tree;
    uint256[NSEATS] public seats;
    address[NWALLETS] public wallets;

    // ghosts
    mapping(uint256 => mapping(address => bool)) public minted;
    mapping(uint256 => uint256) public history;
    mapping(address => uint256) public spent;
    uint256 public burnedSum;
    uint256 public paidSum;
    uint256 public mintCount;
    uint256 public liveCount;
    uint256 public directMints;
    uint256 public delegatedMints;
    uint256 public price;

    constructor(
        SeatPortraits portraits_,
        MockIdentity identity_,
        MockIMD imd_,
        bytes32[15] memory tree_,
        uint256[NSEATS] memory seats_,
        address[NWALLETS] memory wallets_,
        address owner_,
        uint256 price_
    ) {
        portraits = portraits_;
        identity = identity_;
        imd = imd_;
        registry = IDelegateRegistryV2(portraits_.DELEGATE_REGISTRY());
        _tree = tree_;
        seats = seats_;
        wallets = wallets_;
        owner = owner_;
        price = price_;
    }

    function _moveSeat(uint256 seatId, address to) internal {
        address current = identity.ownerOf(seatId);
        if (current != to) {
            vm.prank(current);
            identity.transferFrom(current, to, seatId);
        }
    }

    function _args(uint256 seatId) internal view returns (bytes32 jpg, bytes32 webp, bytes32[] memory proof) {
        proof = new bytes32[](0);
        if (history[seatId] == 0) {
            (jpg, webp) = _hashesFor(seatId);
            proof = _proofFor(_tree, seatId);
        }
    }

    function _record(uint256 seatId, address keeper, address payer, uint256 tokenId) internal {
        assertEq(tokenId, ++mintCount);
        assertEq(portraits.ownerOf(tokenId), keeper);
        minted[seatId][keeper] = true;
        ++history[seatId];
        ++liveCount;
        spent[payer] += price;
        burnedSum += price / 2;
        paidSum += price - price / 2;
    }

    function mintDirect(uint256 seatSeed, uint256 walletSeed) external {
        uint256 seatId = seats[bound(seatSeed, 0, NSEATS - 1)];
        address keeper = wallets[bound(walletSeed, 0, NWALLETS - 1)];
        _moveSeat(seatId, keeper);
        (bytes32 jpg, bytes32 webp, bytes32[] memory proof) = _args(seatId);
        if (minted[seatId][keeper]) {
            vm.expectRevert(SeatPortraits.AlreadyMinted.selector);
            vm.prank(keeper);
            portraits.mint(seatId, jpg, webp, proof, ACK);
            return;
        }
        vm.prank(keeper);
        uint256 tokenId = portraits.mint(seatId, jpg, webp, proof, ACK);
        _record(seatId, keeper, keeper, tokenId);
        ++directMints;
    }

    function mintDelegated(uint256 seatSeed, uint256 vaultSeed, uint256 delegateSeed, uint256 scopeSeed) external {
        uint256 seatId = seats[bound(seatSeed, 0, NSEATS - 1)];
        address vault = wallets[bound(vaultSeed, 0, NWALLETS - 1)];
        address delegate = wallets[bound(delegateSeed, 0, NWALLETS - 1)];
        uint256 scope = bound(scopeSeed, 0, 2);
        _moveSeat(seatId, vault);
        _setDelegation(vault, delegate, scope, seatId, true);
        (bytes32 jpg, bytes32 webp, bytes32[] memory proof) = _args(seatId);
        uint256 vaultBal = imd.balanceOf(vault);

        if (minted[seatId][vault]) {
            vm.expectRevert(SeatPortraits.AlreadyMinted.selector);
            vm.prank(delegate);
            portraits.mintAsDelegate(vault, seatId, jpg, webp, proof, ACK);
        } else {
            vm.prank(delegate);
            uint256 tokenId = portraits.mintAsDelegate(vault, seatId, jpg, webp, proof, ACK);
            _record(seatId, vault, delegate, tokenId);
            ++delegatedMints;
            if (vault != delegate) assertEq(imd.balanceOf(vault), vaultBal, "vault paid");
        }
        // Leave no live delegation behind, so strays below can be checked exactly.
        _setDelegation(vault, delegate, scope, seatId, false);
    }

    /// A delegate with no live delegation, possibly naming a vault that does not hold the seat.
    function strayDelegated(uint256 seatSeed, uint256 vaultSeed, uint256 delegateSeed) external {
        uint256 seatId = seats[bound(seatSeed, 0, NSEATS - 1)];
        address vault = wallets[bound(vaultSeed, 0, NWALLETS - 1)];
        address delegate = wallets[bound(delegateSeed, 0, NWALLETS - 1)];
        (bytes32 jpg, bytes32 webp, bytes32[] memory proof) = _args(seatId);
        bytes4 expected;
        if (minted[seatId][vault]) expected = SeatPortraits.AlreadyMinted.selector;
        else if (identity.ownerOf(seatId) != vault) expected = SeatPortraits.NotSeatHolder.selector;
        else expected = SeatPortraits.NotDelegate.selector;
        vm.expectRevert(expected);
        vm.prank(delegate);
        portraits.mintAsDelegate(vault, seatId, jpg, webp, proof, ACK);
    }

    function transferSeat(uint256 seatSeed, uint256 toSeed) external {
        uint256 seatId = seats[bound(seatSeed, 0, NSEATS - 1)];
        _moveSeat(seatId, wallets[bound(toSeed, 0, NWALLETS - 1)]);
    }

    function burn(uint256 tokenSeed, uint256 callerSeed) external {
        if (mintCount == 0) return;
        uint256 tokenId = bound(tokenSeed, 1, mintCount);
        address caller = wallets[bound(callerSeed, 0, NWALLETS - 1)];
        address holder;
        try portraits.ownerOf(tokenId) returns (address o) {
            holder = o;
        } catch {
            return; // already burned
        }
        if (caller != holder) {
            vm.expectRevert(SeatPortraits.NotTokenOwner.selector);
            vm.prank(caller);
            portraits.burn(tokenId);
            return;
        }
        vm.prank(holder);
        portraits.burn(tokenId);
        --liveCount;
    }

    function lowerPrice(uint256 priceSeed) external {
        if (price <= 1) return;
        uint256 newPrice = bound(priceSeed, 1, price - 1);
        vm.prank(owner);
        portraits.lowerPrice(newPrice);
        price = newPrice;
    }

    function _setDelegation(address from, address to, uint256 scope, uint256 seatId, bool enable) internal {
        vm.prank(from);
        if (scope == 0) registry.delegateAll(to, bytes32(0), enable);
        else if (scope == 1) registry.delegateContract(to, address(identity), bytes32(0), enable);
        else registry.delegateERC721(to, address(identity), seatId, bytes32(0), enable);
    }

    function walletAt(uint256 i) external view returns (address) {
        return wallets[i];
    }

    function seatAt(uint256 i) external view returns (uint256) {
        return seats[i];
    }
}

abstract contract DelegateHandlerFixture is SeatPortraitsFixture {
    DelegateMintHandler internal handler;
    address[5] internal wallets;
    uint256[4] internal seatIds;
    uint256 internal payerBudget;

    function setUp() public override {
        super.setUp();
        DelegateRegistry deployed = new DelegateRegistry();
        vm.etch(portraits.DELEGATE_REGISTRY(), address(deployed).code);

        wallets = [alice, bob, makeAddr("w2"), makeAddr("w3"), makeAddr("w4")];
        // One delegate can pay the full price for every (seat, vault) pair.
        payerBudget = seatIds.length * wallets.length * DEFAULT_PRICE;
        for (uint256 i; i < wallets.length; ++i) {
            imd.mint(wallets[i], payerBudget - imd.balanceOf(wallets[i]));
            _approve(wallets[i], payerBudget);
        }
        seatIds = [uint256(1998), 1999, 0, 1];
        identity.mint(alice, 1998);
        identity.mint(bob, 1);

        handler =
            new DelegateMintHandler(portraits, identity, imd, tree, seatIds, wallets, address(this), DEFAULT_PRICE);

        bytes4[] memory selectors = new bytes4[](6);
        selectors[0] = DelegateMintHandler.mintDirect.selector;
        selectors[1] = DelegateMintHandler.mintDelegated.selector;
        selectors[2] = DelegateMintHandler.strayDelegated.selector;
        selectors[3] = DelegateMintHandler.transferSeat.selector;
        selectors[4] = DelegateMintHandler.burn.selector;
        selectors[5] = DelegateMintHandler.lowerPrice.selector;
        targetContract(address(handler));
        targetSelector(FuzzSelector({addr: address(handler), selectors: selectors}));
    }
}

contract SeatPortraitsDelegateInvariantTest is DelegateHandlerFixture {
    /// forge-config: default.invariant.runs = 256
    /// forge-config: default.invariant.depth = 64
    function invariant_NoCustody() public view {
        assertEq(imd.balanceOf(address(portraits)), 0, "IMD held");
        assertEq(address(portraits).balance, 0, "ETH held");
    }

    /// forge-config: default.invariant.runs = 256
    /// forge-config: default.invariant.depth = 64
    function invariant_OnePrintPerSeatWallet() public view {
        uint256 n = handler.mintCount();
        uint256[4][5] memory counts;
        uint256 live;
        for (uint256 t = 1; t <= n; ++t) {
            (bool ok, bytes memory ret) = address(portraits).staticcall(abi.encodeWithSignature("ownerOf(uint256)", t));
            if (!ok) continue;
            ++live;
            address holder = abi.decode(ret, (address));
            uint256 seatId = portraits.seatOf(t);
            uint256 w = _walletIndex(holder);
            uint256 s = _seatIndex(seatId);
            ++counts[w][s];
            assertLe(counts[w][s], 1, "two prints for one (seat, wallet)");
            assertTrue(portraits.hasMinted(seatId, holder));
        }
        assertEq(live, handler.liveCount());
        assertEq(portraits.totalSupply(), live);

        for (uint256 s; s < 4; ++s) {
            uint256 seatId = seatIds[s];
            assertEq(portraits.keeperCount(seatId), handler.history(seatId), "keeper count");
            address[] memory keepers = portraits.keepersOf(seatId);
            for (uint256 i; i < keepers.length; ++i) {
                for (uint256 j = i + 1; j < keepers.length; ++j) {
                    assertTrue(keepers[i] != keepers[j], "duplicate keeper");
                }
            }
            for (uint256 w; w < 5; ++w) {
                assertEq(portraits.hasMinted(seatId, wallets[w]), handler.minted(seatId, wallets[w]), "hasMinted");
            }
        }
    }

    /// forge-config: default.invariant.runs = 256
    /// forge-config: default.invariant.depth = 64
    function invariant_PaymentsConserved() public view {
        for (uint256 w; w < 5; ++w) {
            assertEq(imd.balanceOf(wallets[w]), payerBudget - handler.spent(wallets[w]), "payer balance");
        }
        assertEq(imd.balanceOf(burnSink), handler.burnedSum(), "burn sink");
        assertEq(imd.balanceOf(payee), handler.paidSum(), "payee");
    }

    function testHandlerExercisesBothPaths() public {
        handler.mintDelegated(1, 0, 2, 0); // seat 1999, vault alice, delegate w2, delegateAll
        handler.mintDirect(1, 1); // seat 1999 moves to bob, direct, keeper 2
        handler.mintDelegated(1, 0, 3, 2); // back to alice: AlreadyMinted path
        handler.strayDelegated(2, 0, 4); // seat 0 held by alice, no delegation: NotDelegate
        handler.strayDelegated(2, 1, 4); // bob does not hold seat 0: NotSeatHolder
        handler.mintDelegated(3, 4, 4, 1); // self-delegated vault w4, contract scope, seat 1
        handler.lowerPrice(7);
        handler.mintDelegated(0, 3, 0, 2); // seat 1998, vault w3, delegate alice, token scope
        handler.burn(1, 0); // alice burns token 1
        handler.mintDirect(1, 0); // alice cannot mint seat 1999 again
        assertEq(handler.delegatedMints(), 3);
        assertEq(handler.directMints(), 1);
        assertEq(handler.liveCount(), 3);
        invariant_NoCustody();
        invariant_OnePrintPerSeatWallet();
        invariant_PaymentsConserved();
    }

    function _walletIndex(address a) internal view returns (uint256) {
        for (uint256 i; i < 5; ++i) {
            if (wallets[i] == a) return i;
        }
        revert("unknown holder");
    }

    function _seatIndex(uint256 seatId) internal view returns (uint256) {
        for (uint256 i; i < 4; ++i) {
            if (seatIds[i] == seatId) return i;
        }
        revert("unknown seat");
    }
}

contract SeatPortraitsDelegateFundingTest is DelegateHandlerFixture {
    function testOneDelegateCanPayForEverySeatWalletPair() public {
        uint256 delegateIndex = 2;
        for (uint256 s; s < seatIds.length; ++s) {
            for (uint256 w; w < wallets.length; ++w) {
                handler.mintDelegated(s, w, delegateIndex, 0);
            }
        }

        assertEq(handler.delegatedMints(), seatIds.length * wallets.length);
        assertEq(imd.balanceOf(wallets[delegateIndex]), 0);
        assertEq(imd.allowance(wallets[delegateIndex], address(portraits)), 0);
        assertEq(handler.spent(wallets[delegateIndex]), payerBudget);
    }
}
