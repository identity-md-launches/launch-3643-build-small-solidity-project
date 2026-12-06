// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

// Registry used here: the delegate.xyz DelegateRegistry v2.0 source, with local formatting (CC0-1.0,
// pragma ^0.8.21) from github.com/delegatexyz/delegate-registry at commit
// acc2674c185e8588d924a88ba91be38d79ad9e6d into test/delegate-registry/. Each test deploys it and
// vm.etch-es its runtime code to SeatPortraits.DELEGATE_REGISTRY (0x00000000000000447e69651d841bD8D104Bed493).
// Small purpose-built contracts below stand in for a hostile or broken registry only where a test says so.

import {Test, Vm} from "forge-std/Test.sol";
import {SafeTransferLib} from "solady/utils/SafeTransferLib.sol";
import {SeatPortraits, IERC5192} from "../src/SeatPortraits.sol";
import {SeatPortraitsFixture} from "./SeatPortraitsFixture.sol";
import {MockIdentity, MockIMD} from "./mocks/SeatPortraitMocks.sol";
import {WalletGas} from "./properties/WalletGas.sol";
import {DelegateRegistry} from "./delegate-registry/DelegateRegistry.sol";
import {IDelegateRegistry as IDelegateRegistryV2} from "./delegate-registry/IDelegateRegistry.sol";

/// @dev Registry stand-ins with broken or hostile behaviour.
contract RevertingRegistry {
    fallback() external {
        revert("no");
    }
}

contract EmptyReturnRegistry {
    fallback() external {
        assembly {
            return(0, 0)
        }
    }
}

contract ShortReturnRegistry {
    fallback() external {
        assembly {
            mstore(0, shl(8, 1)) // 31 bytes ending in 0x01 when read as a word would be shl(8,1)
            return(0, 31)
        }
    }
}

contract ValueRegistry {
    fallback() external {
        assembly {
            mstore(0, 2)
            return(0, 32)
        }
    }
}

/// @dev Returns true, but only after writing its own storage: succeeds under CALL, fails under STATICCALL.
contract WritingRegistry {
    uint256 public calls;

    function checkDelegateForERC721(address, address, address, uint256, bytes32) external returns (bool) {
        ++calls;
        return true;
    }
}

/// @dev Calls back into the collection (a re-entrant mint), swallows the failure, then says yes.
contract ReentrantRegistry {
    SeatPortraits public target;
    bytes public payload;
    bool public lastReentryOk;

    function arm(SeatPortraits target_, bytes calldata payload_) external {
        target = target_;
        payload = payload_;
    }

    function checkDelegateForERC721(address, address, address, uint256, bytes32) external returns (bool) {
        (bool ok,) = address(target).call(payload);
        if (ok) return false; // a successful re-entry would be visible as a NotDelegate failure
        return true;
    }
}

/// @dev Identity whose ownerOf misbehaves in a chosen way.
contract BadIdentity {
    uint256 public mode; // 0 revert, 1 short return, 2 dirty upper bits, 3 empty return
    address public holder;

    function set(uint256 mode_, address holder_) external {
        mode = mode_;
        holder = holder_;
    }

    function ownerOf(uint256) external view returns (address) {
        uint256 m = mode;
        address h = holder;
        assembly {
            if eq(m, 0) { revert(0, 0) }
            if eq(m, 1) {
                mstore(0, h)
                return(0, 31)
            }
            if eq(m, 2) {
                mstore(0, or(h, shl(160, 1)))
                return(0, 32)
            }
            return(0, 0)
        }
    }
}

abstract contract DelegateFixture is SeatPortraitsFixture {
    IDelegateRegistryV2 internal registry;
    address internal hot;
    address internal hot2;
    address internal REG;

    function setUp() public virtual override {
        super.setUp();
        REG = portraits.DELEGATE_REGISTRY();
        assertEq(REG, 0x00000000000000447e69651d841bD8D104Bed493);
        DelegateRegistry deployed = new DelegateRegistry();
        vm.etch(REG, address(deployed).code);
        registry = IDelegateRegistryV2(REG);

        hot = makeAddr("hot");
        hot2 = makeAddr("hot2");
        imd.mint(hot, BALANCE);
        imd.mint(hot2, BALANCE);
        _approve(hot, BALANCE);
        _approve(hot2, BALANCE);
    }

    // scope: 0 all, 1 contract(identity), 2 erc721(identity, seat)
    function _delegate(address from, address to, uint256 scope, uint256 seatId, bool enable) internal {
        _delegateRights(from, to, scope, seatId, bytes32(0), enable);
    }

    function _delegateRights(address from, address to, uint256 scope, uint256 seatId, bytes32 rights, bool enable)
        internal
    {
        vm.prank(from);
        if (scope == 0) registry.delegateAll(to, rights, enable);
        else if (scope == 1) registry.delegateContract(to, address(identity), rights, enable);
        else registry.delegateERC721(to, address(identity), seatId, rights, enable);
    }

    function _first(address delegate, address vault, uint256 seatId) internal returns (uint256 tokenId) {
        (bytes32 jpg, bytes32 webp) = _hashesFor(seatId);
        bytes32[] memory proof = _proofFor(tree, seatId);
        vm.prank(delegate);
        tokenId = portraits.mintAsDelegate(vault, seatId, jpg, webp, proof, ACK);
        _assertNoCustody(portraits, imd);
    }

    function _again(address delegate, address vault, uint256 seatId) internal returns (uint256 tokenId) {
        vm.prank(delegate);
        tokenId = portraits.mintAsDelegate(vault, seatId, bytes32(0), bytes32(0), new bytes32[](0), ACK);
        _assertNoCustody(portraits, imd);
    }

    function _expectFirstReverts(address delegate, address vault, uint256 seatId, bytes4 sel) internal {
        (bytes32 jpg, bytes32 webp) = _hashesFor(seatId);
        bytes32[] memory proof = _proofFor(tree, seatId);
        vm.prank(delegate);
        vm.expectRevert(sel);
        portraits.mintAsDelegate(vault, seatId, jpg, webp, proof, ACK);
    }

    function _expectAgainReverts(address delegate, address vault, uint256 seatId, bytes4 sel) internal {
        vm.prank(delegate);
        vm.expectRevert(sel);
        portraits.mintAsDelegate(vault, seatId, bytes32(0), bytes32(0), new bytes32[](0), ACK);
    }

    function _expectDirectReverts(address caller, uint256 seatId, bool proven, bytes4 sel) internal {
        bytes32 jpg;
        bytes32 webp;
        bytes32[] memory proof;
        if (!proven) {
            (jpg, webp) = _hashesFor(seatId);
            proof = _proofFor(tree, seatId);
        }
        vm.prank(caller);
        vm.expectRevert(sel);
        portraits.mint(seatId, jpg, webp, proof, ACK);
    }
}

contract SeatPortraitsDelegateTest is DelegateFixture, WalletGas {
    // ------------------------------------------------------------------ direct path unchanged

    function testDirectMintWithRegistryPresentNeverCallsRegistry() public {
        _delegate(alice, hot, 0, 0, true);
        vm.expectCall(REG, bytes(""), 0);
        vm.recordLogs();
        uint256 tokenId = _mintFirst(1999, alice);
        Vm.Log[] memory logs = vm.getRecordedLogs();
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].emitter == address(portraits)) {
                assertNotEq(logs[i].topics[0], SeatPortraits.MintedByDelegate.selector, "direct mint logged delegate");
            }
        }
        assertEq(tokenId, 1);
        assertEq(portraits.ownerOf(1), alice);
        assertTrue(portraits.hasMinted(1999, alice));
    }

    function testDirectMintWithNoCodeAtRegistry() public {
        vm.etch(REG, bytes(""));
        uint256 tokenId = _mintFirst(1999, alice);
        assertEq(portraits.ownerOf(tokenId), alice);
        _transferSeat(1999, alice, bob);
        uint256 t2 = _mintAgain(1999, bob);
        assertEq(portraits.ownerOf(t2), bob);
        assertEq(portraits.keeperCount(1999), 2);
    }

    function testDirectMintStillRequiresOwnerEvenIfDelegated() public {
        // A delegate cannot use the direct path for the vault's seat.
        _delegate(alice, hot, 0, 0, true);
        _expectDirectReverts(hot, 1999, false, SeatPortraits.NotSeatHolder.selector);
    }

    // ------------------------------------------------------------------ successful delegated mints

    function testDelegatedMintDelegateAll() public {
        _checkScope(0, DEFAULT_PRICE);
    }

    function testDelegatedMintDelegateContract() public {
        _checkScope(1, DEFAULT_PRICE);
    }

    function testDelegatedMintDelegateERC721() public {
        _checkScope(2, DEFAULT_PRICE);
    }

    function testDelegatedMintDelegateAllOddPrice() public {
        _checkScope(0, 1e18 + 1);
    }

    function testDelegatedMintDelegateContractOddPrice() public {
        _checkScope(1, 3);
    }

    function testDelegatedMintDelegateERC721OddPrice() public {
        _checkScope(2, 1);
    }

    function _checkScope(uint256 scope, uint256 price) internal {
        uint256 seatId = 1999;
        if (price != DEFAULT_PRICE) portraits.lowerPrice(price);
        _delegate(alice, hot, scope, seatId, true);
        // Vault holds IMD and has approved the collection (fixture): it must not be touched.
        assertEq(imd.allowance(alice, address(portraits)), BALANCE);

        uint256 vaultBal = imd.balanceOf(alice);
        uint256 hotBal = imd.balanceOf(hot);
        uint256 hotAllowance = imd.allowance(hot, address(portraits));
        uint256 sinkBal = imd.balanceOf(burnSink);
        uint256 payeeBal = imd.balanceOf(payee);

        (bytes32 jpg, bytes32 webp) = _hashesFor(seatId);
        bytes32[] memory proof = _proofFor(tree, seatId);

        vm.expectCall(
            REG,
            abi.encodeCall(
                IDelegateRegistryV2.checkDelegateForERC721, (hot, alice, address(identity), seatId, bytes32(0))
            ),
            1
        );
        vm.expectEmit(address(portraits));
        emit IERC5192.Locked(1);
        vm.expectEmit(address(portraits));
        emit SeatPortraits.Kept(seatId, alice, 1, 1, price, price / 2);
        vm.expectEmit(address(portraits));
        emit SeatPortraits.MintedByDelegate(seatId, alice, hot, 1);

        vm.recordLogs();
        vm.prank(hot);
        uint256 tokenId = portraits.mintAsDelegate(alice, seatId, jpg, webp, proof, ACK);
        Vm.Log[] memory logs = vm.getRecordedLogs();

        assertEq(tokenId, 1);
        assertEq(portraits.ownerOf(tokenId), alice);
        assertEq(portraits.balanceOf(alice), 1);
        assertEq(portraits.balanceOf(hot), 0);
        assertEq(portraits.totalSupply(), 1);
        address[] memory keepers = portraits.keepersOf(seatId);
        assertEq(keepers.length, 1);
        assertEq(keepers[0], alice);
        assertEq(portraits.keeperCount(seatId), 1);
        assertTrue(portraits.hasMinted(seatId, alice));
        assertFalse(portraits.hasMinted(seatId, hot));
        assertEq(portraits.keeperIndexOf(tokenId), 1);
        assertEq(portraits.seatOf(tokenId), seatId);
        assertTrue(portraits.isProven(seatId));
        (bytes32 sj, bytes32 sw) = portraits.hashesOf(seatId);
        assertEq(sj, jpg);
        assertEq(sw, webp);
        assertTrue(portraits.locked(tokenId));

        // Money: only the delegate pays; exact split.
        assertEq(imd.balanceOf(alice), vaultBal, "vault IMD touched");
        assertEq(imd.allowance(alice, address(portraits)), BALANCE, "vault allowance touched");
        assertEq(imd.balanceOf(hot), hotBal - price);
        assertEq(imd.allowance(hot, address(portraits)), hotAllowance - price);
        assertEq(imd.balanceOf(burnSink), sinkBal + price / 2);
        assertEq(imd.balanceOf(payee), payeeBal + (price - price / 2));
        _assertNoCustody(portraits, imd);

        // Every IMD Transfer log has the delegate as sender; none comes from the vault.
        uint256 transfers;
        bool sawDelegateEvent;
        bytes32 transferSig = keccak256("Transfer(address,address,uint256)");
        for (uint256 i; i < logs.length; ++i) {
            if (logs[i].emitter == address(portraits) && logs[i].topics[0] == SeatPortraits.MintedByDelegate.selector) {
                sawDelegateEvent = true;
            }
            if (logs[i].emitter == address(imd) && logs[i].topics[0] == transferSig) {
                assertTrue(sawDelegateEvent, "IMD transfer preceded MintedByDelegate");
                ++transfers;
                assertEq(address(uint160(uint256(logs[i].topics[1]))), hot);
            }
        }
        assertEq(transfers, 2);
    }

    function testDelegatedMintTokenURINamesKeeperOne() public {
        _delegate(alice, hot, 0, 0, true);
        uint256 tokenId = _first(hot, alice, 1999);
        // tokenURI resolves against the vault, which owns the print.
        assertGt(bytes(portraits.tokenURI(tokenId)).length, 0);
        assertEq(portraits.keeperIndexOf(tokenId), 1);
    }

    function testVaultCallingItselfStillAsksRegistry() public {
        // No special case for msg.sender == vault: without a self-delegation it fails.
        _expectFirstReverts(alice, alice, 1999, SeatPortraits.NotDelegate.selector);
        // With a self-delegation it succeeds and the vault pays.
        _delegate(alice, alice, 0, 0, true);
        uint256 before = imd.balanceOf(alice);
        vm.expectCall(
            REG,
            abi.encodeCall(
                IDelegateRegistryV2.checkDelegateForERC721, (alice, alice, address(identity), 1999, bytes32(0))
            ),
            1
        );
        uint256 tokenId = _first(alice, alice, 1999);
        assertEq(portraits.ownerOf(tokenId), alice);
        assertEq(imd.balanceOf(alice), before - DEFAULT_PRICE);
    }

    function testMintsToVaultWithoutReceiverHook() public {
        // The vault is a contract with no onERC721Received: _mint, not _safeMint.
        MockIMD vaultCode = new MockIMD(); // any contract without the receiver hook
        address vault = address(vaultCode);
        _transferSeat(1999, alice, vault);
        _delegate(vault, hot, 0, 0, true);
        uint256 tokenId = _first(hot, vault, 1999);
        assertEq(portraits.ownerOf(tokenId), vault);
    }

    function testDelegationCheckedAtMintTimeOnly() public {
        _delegate(alice, hot, 0, 0, true);
        uint256 tokenId = _first(hot, alice, 1999);
        _delegate(alice, hot, 0, 0, false);
        _transferSeat(1999, alice, bob);
        assertEq(portraits.ownerOf(tokenId), alice);
        assertTrue(portraits.hasMinted(1999, alice));
        assertEq(portraits.keeperIndexOf(tokenId), 1);
    }

    // ------------------------------------------------------------------ NotDelegate

    function testNotDelegateNoDelegation() public {
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testNotDelegateRevokedAll() public {
        _delegate(alice, hot, 0, 0, true);
        _delegate(alice, hot, 0, 0, false);
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testNotDelegateRevokedContract() public {
        _delegate(alice, hot, 1, 0, true);
        _delegate(alice, hot, 1, 0, false);
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testNotDelegateRevokedERC721() public {
        _delegate(alice, hot, 2, 1999, true);
        _delegate(alice, hot, 2, 1999, false);
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testNotDelegateDelegationToAnotherDelegate() public {
        for (uint256 scope; scope < 3; ++scope) {
            _delegate(alice, hot2, scope, 1999, true);
        }
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testNotDelegateDelegationFromAnotherWallet() public {
        // bob (not the vault) delegates everything to hot.
        for (uint256 scope; scope < 3; ++scope) {
            _delegate(bob, hot, scope, 1999, true);
        }
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testNotDelegateContractScopeForAnotherContract() public {
        vm.prank(alice);
        registry.delegateContract(hot, address(portraits), bytes32(0), true);
        vm.prank(alice);
        registry.delegateContract(hot, address(imd), bytes32(0), true);
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testNotDelegateTokenScopeForAnotherSeat() public {
        _delegate(alice, hot, 2, 0, true); // seat 0, also alice's
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
        // but seat 0 works
        uint256 tokenId = _first(hot, alice, 0);
        assertEq(portraits.ownerOf(tokenId), alice);
    }

    function testNotDelegateTokenScopeForAnotherContract() public {
        vm.prank(alice);
        registry.delegateERC721(hot, address(portraits), 1999, bytes32(0), true);
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testNotDelegateRightsOnlyAllScopes() public {
        bytes32 rights = bytes32("mint");
        for (uint256 scope; scope < 3; ++scope) {
            _delegateRights(alice, hot, scope, 1999, rights, true);
        }
        // Sanity: the registry does see these with the matching rights.
        assertTrue(registry.checkDelegateForERC721(hot, alice, address(identity), 1999, rights));
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testNotDelegateNoCodeAtRegistry() public {
        _delegate(alice, hot, 0, 0, true);
        vm.etch(REG, bytes(""));
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testNotDelegateRegistryReverts() public {
        vm.etch(REG, address(new RevertingRegistry()).code);
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testNotDelegateRegistryReturnsEmpty() public {
        vm.etch(REG, address(new EmptyReturnRegistry()).code);
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testNotDelegateRegistryReturnsShort() public {
        vm.etch(REG, address(new ShortReturnRegistry()).code);
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testNotDelegateRegistryReturnsTwo() public {
        vm.etch(REG, address(new ValueRegistry()).code);
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testNotDelegateRegistryReturnsDirtyTrue() public {
        bytes4 check = IDelegateRegistryV2.checkDelegateForERC721.selector;
        vm.mockCall(REG, check, abi.encode(uint256(257)));
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);

        vm.mockCall(REG, check, abi.encode((uint256(1) << 255) | 1));
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testRegistryUsesFirstWordWhenReturnHasTrailingData() public {
        bytes4 check = IDelegateRegistryV2.checkDelegateForERC721.selector;
        vm.mockCall(REG, check, abi.encode(uint256(257), uint256(1)));
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);

        vm.mockCall(REG, check, abi.encode(uint256(1), uint256(257)));
        assertEq(portraits.ownerOf(_first(hot, alice, 1999)), alice);
    }

    function testRegistryIsStaticcalled() public {
        // A registry that writes storage returns true under CALL but fails under STATICCALL.
        vm.etch(REG, address(new WritingRegistry()).code);
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
        assertEq(WritingRegistry(REG).calls(), 0);
    }

    function testReentrantRegistryChangesNothing() public {
        vm.etch(REG, address(new ReentrantRegistry()).code);
        // The registry holds seat 2 and IMD, and inside the check tries a direct mint that would
        // succeed in a normal call. Under STATICCALL it must fail and leave nothing behind.
        identity.mint(REG, 2);
        imd.mint(REG, BALANCE);
        _approve(REG, BALANCE);
        (bytes32 j2, bytes32 w2) = _hashesFor(2);
        bytes memory payload = abi.encodeCall(SeatPortraits.mint, (2, j2, w2, _proofFor(tree, 2), ACK));
        ReentrantRegistry(REG).arm(portraits, payload);

        uint256 tokenId = _first(hot, alice, 1999);
        assertEq(tokenId, 1);
        assertEq(portraits.totalSupply(), 1);
        assertEq(portraits.keeperCount(2), 0);
        assertEq(portraits.keeperCount(1999), 1);
        assertEq(portraits.balanceOf(REG), 0);
        assertEq(imd.balanceOf(REG), BALANCE);

        // Control: the same payload succeeds outside a static context.
        vm.prank(REG);
        (bool ok,) = address(portraits).call(payload);
        assertTrue(ok, "control mint failed");
        assertEq(portraits.keeperCount(2), 1);
    }

    // ------------------------------------------------------------------ NotSeatHolder

    function testNotSeatHolderVaultDoesNotOwnSeat() public {
        _delegate(bob, hot, 0, 0, true);
        _expectFirstReverts(hot, bob, 1999, SeatPortraits.NotSeatHolder.selector);
    }

    function testNotSeatHolderWhenDelegateOwnsSeat() public {
        _transferSeat(1999, alice, hot);
        _delegate(bob, hot, 0, 0, true);
        _expectFirstReverts(hot, bob, 1999, SeatPortraits.NotSeatHolder.selector);
    }

    function testNotSeatHolderVaultZero() public {
        _expectFirstReverts(hot, address(0), 1999, SeatPortraits.NotSeatHolder.selector);
        // seat that does not exist on identity: ownerOf reverts
        _expectFirstReverts(hot, address(0), 1, SeatPortraits.NotSeatHolder.selector);
    }

    function testNotSeatHolderSeatNotMinted() public {
        _delegate(alice, hot, 0, 0, true);
        _expectFirstReverts(hot, alice, 1, SeatPortraits.NotSeatHolder.selector);
    }

    function testNotSeatHolderPrecedesNotDelegate() public {
        // No delegation and wrong vault: NotSeatHolder comes first.
        _expectFirstReverts(hot, bob, 1999, SeatPortraits.NotSeatHolder.selector);
    }

    function testSeatMovedOldOwnersDelegate() public {
        _delegate(alice, hot, 0, 0, true);
        _transferSeat(1999, alice, bob);
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotSeatHolder.selector);
        _expectFirstReverts(hot, bob, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testSeatMovedOldOwnersDelegateTokenScope() public {
        _delegate(alice, hot, 2, 1999, true);
        _transferSeat(1999, alice, bob);
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotSeatHolder.selector);
        _expectFirstReverts(hot, bob, 1999, SeatPortraits.NotDelegate.selector);
    }

    function testNotSeatHolderMalformedIdentity() public {
        BadIdentity bad = new BadIdentity();
        SeatPortraits p = new SeatPortraits(
            address(bad),
            address(imd),
            burnSink,
            payee,
            tree[0],
            ART_BASE,
            EXTERNAL_BASE,
            "Seat Keepers",
            "KEEPER",
            DEFAULT_PRICE
        );
        vm.prank(hot);
        imd.approve(address(p), BALANCE);
        vm.prank(alice);
        registry.delegateAll(hot, bytes32(0), true);
        (bytes32 jpg, bytes32 webp) = _hashesFor(1999);
        bytes32[] memory proof = _proofFor(tree, 1999);
        for (uint256 mode; mode < 4; ++mode) {
            bad.set(mode, alice);
            vm.prank(hot);
            vm.expectRevert(SeatPortraits.NotSeatHolder.selector);
            p.mintAsDelegate(alice, 1999, jpg, webp, proof, ACK);
        }
        // control: a well-formed answer (mode 4 is not used; flip to a clean holder via mode 2 off)
    }

    // ------------------------------------------------------------------ AlreadyMinted

    function testAlreadyMintedSameDelegateTwice() public {
        _delegate(alice, hot, 0, 0, true);
        _first(hot, alice, 1999);
        _expectAgainReverts(hot, alice, 1999, SeatPortraits.AlreadyMinted.selector);
    }

    function testAlreadyMintedSecondDelegate() public {
        _delegate(alice, hot, 0, 0, true);
        _delegate(alice, hot2, 1, 0, true);
        _first(hot, alice, 1999);
        _expectAgainReverts(hot2, alice, 1999, SeatPortraits.AlreadyMinted.selector);
    }

    function testAlreadyMintedDirectAfterDelegated() public {
        _delegate(alice, hot, 0, 0, true);
        _first(hot, alice, 1999);
        _expectDirectReverts(alice, 1999, true, SeatPortraits.AlreadyMinted.selector);
    }

    function testAlreadyMintedDelegatedAfterDirect() public {
        _delegate(alice, hot, 0, 0, true);
        _mintFirst(1999, alice);
        _expectAgainReverts(hot, alice, 1999, SeatPortraits.AlreadyMinted.selector);
    }

    function testAlreadyMintedPrecedesNotDelegate() public {
        _delegate(alice, hot, 0, 0, true);
        _first(hot, alice, 1999);
        _delegate(alice, hot, 0, 0, false);
        _expectAgainReverts(hot, alice, 1999, SeatPortraits.AlreadyMinted.selector);
        // and precedes NotSeatHolder
        _transferSeat(1999, alice, bob);
        _expectAgainReverts(hot2, alice, 1999, SeatPortraits.AlreadyMinted.selector);
    }

    function testNoRemintAfterVaultBurnsDelegatedPrint() public {
        _delegate(alice, hot, 0, 0, true);
        uint256 tokenId = _first(hot, alice, 1999);
        vm.prank(alice);
        portraits.burn(tokenId);
        assertEq(portraits.totalSupply(), 0);
        assertEq(portraits.balanceOf(alice), 0);
        assertTrue(portraits.hasMinted(1999, alice));
        _expectAgainReverts(hot, alice, 1999, SeatPortraits.AlreadyMinted.selector);
        _expectDirectReverts(alice, 1999, true, SeatPortraits.AlreadyMinted.selector);
    }

    function testDelegateUsesUpVaultsOnePrint() public {
        _delegate(alice, hot, 0, 0, true);
        _first(hot, alice, 1999);
        // The vault can no longer mint its own print of this seat.
        _expectDirectReverts(alice, 1999, true, SeatPortraits.AlreadyMinted.selector);
        // But other seats of the vault are independent.
        uint256 t = _mintFirst(0, alice);
        assertEq(portraits.ownerOf(t), alice);
    }

    // ------------------------------------------------------------------ art proof, ack, range

    function testNewHolderMintsKeeperTwoDirectAfterDelegated() public {
        _delegate(alice, hot, 0, 0, true);
        _first(hot, alice, 1999);
        _transferSeat(1999, alice, bob);
        uint256 t = _mintAgain(1999, bob);
        assertEq(portraits.keeperIndexOf(t), 2);
        assertEq(portraits.ownerOf(t), bob);
    }

    function testNewHoldersDelegateMintsKeeperTwo() public {
        _mintFirst(1999, alice);
        _transferSeat(1999, alice, bob);
        _delegate(bob, hot2, 2, 1999, true);
        uint256 sinkBefore = imd.balanceOf(burnSink);
        uint256 bobBefore = imd.balanceOf(bob);
        vm.expectEmit(address(portraits));
        emit SeatPortraits.Kept(1999, bob, 2, 2, DEFAULT_PRICE, DEFAULT_PRICE / 2);
        vm.expectEmit(address(portraits));
        emit SeatPortraits.MintedByDelegate(1999, bob, hot2, 2);
        uint256 t = _again(hot2, bob, 1999);
        assertEq(t, 2);
        assertEq(portraits.keeperIndexOf(t), 2);
        assertEq(portraits.ownerOf(t), bob);
        address[] memory k = portraits.keepersOf(1999);
        assertEq(k.length, 2);
        assertEq(k[0], alice);
        assertEq(k[1], bob);
        assertEq(imd.balanceOf(bob), bobBefore);
        assertEq(imd.balanceOf(burnSink), sinkBefore + DEFAULT_PRICE / 2);
        (bytes32 jpg, bytes32 webp) = _hashesFor(1999);
        (bytes32 sj, bytes32 sw) = portraits.hashesOf(1999);
        assertEq(sj, jpg);
        assertEq(sw, webp);
    }

    function testDelegatedFirstPrintNeedsProof() public {
        _delegate(alice, hot, 0, 0, true);
        (bytes32 jpg, bytes32 webp) = _hashesFor(1999);
        bytes32[] memory proof = _proofFor(tree, 1999);

        // empty proof
        vm.prank(hot);
        vm.expectRevert(SeatPortraits.InvalidArtProof.selector);
        portraits.mintAsDelegate(alice, 1999, jpg, webp, new bytes32[](0), ACK);
        // zero hashes, empty proof
        vm.prank(hot);
        vm.expectRevert(SeatPortraits.InvalidArtProof.selector);
        portraits.mintAsDelegate(alice, 1999, bytes32(0), bytes32(0), new bytes32[](0), ACK);
        // proof of another seat
        bytes32[] memory otherProof = _proofFor(tree, 0);
        vm.prank(hot);
        vm.expectRevert(SeatPortraits.InvalidArtProof.selector);
        portraits.mintAsDelegate(alice, 1999, jpg, webp, otherProof, ACK);
        // wrong hash
        vm.prank(hot);
        vm.expectRevert(SeatPortraits.InvalidArtProof.selector);
        portraits.mintAsDelegate(alice, 1999, jpg, bytes32(uint256(webp) ^ 1), proof, ACK);
        // tampered proof element
        proof[1] = bytes32(uint256(proof[1]) ^ 1);
        vm.prank(hot);
        vm.expectRevert(SeatPortraits.InvalidArtProof.selector);
        portraits.mintAsDelegate(alice, 1999, jpg, webp, proof, ACK);

        assertFalse(portraits.isProven(1999));
        assertEq(portraits.totalSupply(), 0);
    }

    function testNotDelegatePrecedesArtProof() public {
        vm.prank(hot);
        vm.expectRevert(SeatPortraits.NotDelegate.selector);
        portraits.mintAsDelegate(alice, 1999, bytes32(0), bytes32(0), new bytes32[](0), ACK);
    }

    function testUnexpectedArtProofOnProvenSeat() public {
        _delegate(alice, hot, 0, 0, true);
        _first(hot, alice, 0);
        _transferSeat(0, alice, bob);
        _delegate(bob, hot, 0, 0, true);
        (bytes32 jpg, bytes32 webp) = _hashesFor(0);
        bytes32[] memory proof = _proofFor(tree, 0);

        vm.startPrank(hot);
        vm.expectRevert(SeatPortraits.UnexpectedArtProof.selector);
        portraits.mintAsDelegate(bob, 0, jpg, webp, proof, ACK);
        vm.expectRevert(SeatPortraits.UnexpectedArtProof.selector);
        portraits.mintAsDelegate(bob, 0, jpg, bytes32(0), new bytes32[](0), ACK);
        vm.expectRevert(SeatPortraits.UnexpectedArtProof.selector);
        portraits.mintAsDelegate(bob, 0, bytes32(0), webp, new bytes32[](0), ACK);
        vm.expectRevert(SeatPortraits.UnexpectedArtProof.selector);
        portraits.mintAsDelegate(bob, 0, bytes32(0), bytes32(0), proof, ACK);
        vm.stopPrank();
        assertEq(portraits.keeperCount(0), 1);
    }

    function testWrongAck() public {
        _delegate(alice, hot, 0, 0, true);
        (bytes32 jpg, bytes32 webp) = _hashesFor(1999);
        bytes32[] memory proof = _proofFor(tree, 1999);
        vm.startPrank(hot);
        vm.expectRevert(SeatPortraits.InvalidAcknowledgement.selector);
        portraits.mintAsDelegate(alice, 1999, jpg, webp, proof, bytes32(0));
        vm.expectRevert(SeatPortraits.InvalidAcknowledgement.selector);
        portraits.mintAsDelegate(alice, 1999, jpg, webp, proof, keccak256("Art only."));
        vm.stopPrank();
        // Ack precedes AlreadyMinted, NotSeatHolder and NotDelegate.
        _first(hot, alice, 1999);
        vm.prank(hot2);
        vm.expectRevert(SeatPortraits.InvalidAcknowledgement.selector);
        portraits.mintAsDelegate(alice, 1999, bytes32(0), bytes32(0), new bytes32[](0), bytes32(0));
    }

    function testSeatOutOfRange() public {
        _delegate(alice, hot, 0, 0, true);
        vm.startPrank(hot);
        vm.expectRevert(SeatPortraits.SeatOutOfRange.selector);
        portraits.mintAsDelegate(alice, 2000, bytes32(0), bytes32(0), new bytes32[](0), ACK);
        vm.expectRevert(SeatPortraits.SeatOutOfRange.selector);
        portraits.mintAsDelegate(alice, type(uint256).max, bytes32(0), bytes32(0), new bytes32[](0), bytes32(0));
        vm.expectRevert(SeatPortraits.SeatOutOfRange.selector);
        portraits.mintAsDelegate(address(0), 2000, bytes32(0), bytes32(0), new bytes32[](0), ACK);
        vm.stopPrank();
    }

    // ------------------------------------------------------------------ multiple vaults, payment failures

    function testOneDelegateTwoVaults() public {
        identity.mint(bob, 1);
        _delegate(alice, hot, 0, 0, true);
        _delegate(bob, hot, 1, 0, true);
        uint256 hotBefore = imd.balanceOf(hot);
        uint256 a = _first(hot, alice, 1999);
        uint256 b = _first(hot, bob, 1);
        assertEq(portraits.ownerOf(a), alice);
        assertEq(portraits.ownerOf(b), bob);
        assertEq(portraits.balanceOf(hot), 0);
        assertEq(imd.balanceOf(hot), hotBefore - 2 * DEFAULT_PRICE);
        assertEq(imd.balanceOf(alice), BALANCE);
        assertEq(imd.balanceOf(bob), BALANCE);
        assertTrue(portraits.hasMinted(1999, alice));
        assertTrue(portraits.hasMinted(1, bob));
        assertFalse(portraits.hasMinted(1, alice));
        assertFalse(portraits.hasMinted(1999, bob));
    }

    function testOneDelegateTwoVaultsSameSeat() public {
        _delegate(alice, hot, 0, 0, true);
        _delegate(bob, hot, 0, 0, true);
        _first(hot, alice, 1999);
        _transferSeat(1999, alice, bob);
        uint256 t = _again(hot, bob, 1999);
        assertEq(portraits.ownerOf(t), bob);
        assertEq(portraits.keeperCount(1999), 2);
    }

    function _assertNothingChanged() internal view {
        assertEq(portraits.totalSupply(), 0);
        assertEq(portraits.keeperCount(1999), 0);
        assertFalse(portraits.hasMinted(1999, alice));
        assertFalse(portraits.isProven(1999));
        assertEq(portraits.balanceOf(alice), 0);
        assertEq(imd.balanceOf(burnSink), 0);
        assertEq(imd.balanceOf(payee), 0);
        assertEq(imd.balanceOf(alice), BALANCE);
        _assertNoCustody(portraits, imd);
    }

    function testShortAllowanceReverts() public {
        _delegate(alice, hot, 0, 0, true);
        _approve(hot, DEFAULT_PRICE - 1);
        _expectFirstReverts(hot, alice, 1999, SafeTransferLib.TransferFromFailed.selector);
        _assertNothingChanged();
        assertEq(imd.balanceOf(hot), BALANCE);
    }

    function testAllowanceForBurnHalfOnlyReverts() public {
        // First transfer succeeds, second fails: the whole mint must unwind.
        _delegate(alice, hot, 0, 0, true);
        _approve(hot, DEFAULT_PRICE / 2);
        _expectFirstReverts(hot, alice, 1999, SafeTransferLib.TransferFromFailed.selector);
        _assertNothingChanged();
        assertEq(imd.allowance(hot, address(portraits)), DEFAULT_PRICE / 2);
    }

    function testShortBalanceReverts() public {
        _delegate(alice, hot, 0, 0, true);
        vm.prank(hot);
        imd.transfer(bob, BALANCE - DEFAULT_PRICE + 1);
        _expectFirstReverts(hot, alice, 1999, SafeTransferLib.TransferFromFailed.selector);
        _assertNothingChanged();
        assertEq(imd.balanceOf(hot), DEFAULT_PRICE - 1);
    }

    function testNoAllowanceRevertsEvenIfVaultApproved() public {
        _delegate(alice, hot, 0, 0, true);
        _approve(hot, 0);
        _expectFirstReverts(hot, alice, 1999, SafeTransferLib.TransferFromFailed.selector);
        _assertNothingChanged();
    }

    // ------------------------------------------------------------------ no powers for the delegate

    function testDelegateCannotBurnMoveOrApprove() public {
        _delegate(alice, hot, 0, 0, true);
        uint256 t = _first(hot, alice, 1999);
        vm.startPrank(hot);
        vm.expectRevert(SeatPortraits.NotTokenOwner.selector);
        portraits.burn(t);
        vm.expectRevert(SeatPortraits.Soulbound.selector);
        portraits.transferFrom(alice, hot, t);
        vm.expectRevert(SeatPortraits.Soulbound.selector);
        portraits.safeTransferFrom(alice, hot, t);
        vm.expectRevert(SeatPortraits.Soulbound.selector);
        portraits.safeTransferFrom(alice, hot, t, "");
        vm.expectRevert(SeatPortraits.Soulbound.selector);
        portraits.approve(hot, t);
        vm.expectRevert(SeatPortraits.Soulbound.selector);
        portraits.setApprovalForAll(hot, true);
        vm.stopPrank();
        assertEq(portraits.ownerOf(t), alice);
        assertEq(portraits.getApproved(t), address(0));
        assertFalse(portraits.isApprovedForAll(alice, hot));
        // The vault itself can burn.
        vm.prank(alice);
        portraits.burn(t);
        assertEq(portraits.balanceOf(alice), 0);
    }

    function testMintAsDelegateRejectsETH() public {
        _delegate(alice, hot, 0, 0, true);
        vm.deal(hot, 1 ether);
        (bytes32 jpg, bytes32 webp) = _hashesFor(1999);
        bytes32[] memory proof = _proofFor(tree, 1999);
        vm.prank(hot);
        (bool ok,) = address(portraits).call{value: 1}(
            abi.encodeCall(SeatPortraits.mintAsDelegate, (alice, 1999, jpg, webp, proof, ACK))
        );
        assertFalse(ok, "mintAsDelegate accepted ETH");
        _assertNothingChanged();
    }

    // ------------------------------------------------------------------ wallet gas

    function testDelegatedFirstMintSameAtWalletGas() public {
        _delegate(alice, hot, 2, 1999, true);
        (bytes32 jpg, bytes32 webp) = _hashesFor(1999);
        bytes32[] memory proof = _proofFor(tree, 1999);
        assertSameAtWalletGas(
            hot, address(portraits), abi.encodeCall(SeatPortraits.mintAsDelegate, (alice, 1999, jpg, webp, proof, ACK))
        );
    }

    function testDelegatedProvenMintSameAtWalletGas() public {
        _mintFirst(1999, alice);
        _transferSeat(1999, alice, bob);
        _delegate(bob, hot, 0, 0, true);
        assertSameAtWalletGas(
            hot,
            address(portraits),
            abi.encodeCall(SeatPortraits.mintAsDelegate, (bob, 1999, bytes32(0), bytes32(0), new bytes32[](0), ACK))
        );
    }

    function testDirectMintSameAtWalletGasWithRegistry() public {
        _delegate(alice, hot, 0, 0, true);
        (bytes32 jpg, bytes32 webp) = _hashesFor(0);
        assertSameAtWalletGas(
            alice, address(portraits), abi.encodeCall(SeatPortraits.mint, (0, jpg, webp, _proofFor(tree, 0), ACK))
        );
    }

    // ------------------------------------------------------------------ fuzz

    function _okActor(address a) internal view returns (bool) {
        return a != address(0) && uint160(a) > 0x10000 && a != address(portraits) && a != address(imd)
            && a != address(identity) && a != burnSink && a != payee && a != REG && a != address(this)
            && a != address(vm) && a != alice && a != bob && a != hot && a != hot2
            && a != 0x000000000000000000636F6e736F6c652e6c6f67 && a != 0x4e59b44847b379578588920cA78FbF26c0B4956C;
    }

    /// forge-config: default.fuzz.runs = 512
    function testFuzzDelegatedMint(address vault, address delegate, uint256 seatSeed, uint256 price, uint256 scope)
        public
    {
        vm.assume(_okActor(vault) && _okActor(delegate) && vault != delegate);
        uint256 seatId = (1996 + bound(seatSeed, 0, 7)) % 2000;
        price = bound(price, 1, DEFAULT_PRICE);
        scope = bound(scope, 0, 2);
        if (price != DEFAULT_PRICE) portraits.lowerPrice(price);

        if (seatId == 0 || seatId == 1999) _transferSeat(seatId, alice, vault);
        else identity.mint(vault, seatId);

        imd.mint(delegate, price);
        _approve(delegate, price);
        imd.mint(vault, 7);
        _approve(vault, type(uint256).max);

        // Before delegation: NotDelegate.
        _expectFirstReverts(delegate, vault, seatId, SeatPortraits.NotDelegate.selector);
        _delegate(vault, delegate, scope, seatId, true);

        vm.expectEmit(address(portraits));
        emit SeatPortraits.MintedByDelegate(seatId, vault, delegate, 1);
        uint256 t = _first(delegate, vault, seatId);
        assertEq(t, 1);
        assertEq(portraits.ownerOf(t), vault);
        assertEq(portraits.balanceOf(delegate), 0);
        assertTrue(portraits.hasMinted(seatId, vault));
        assertFalse(portraits.hasMinted(seatId, delegate));
        assertEq(imd.balanceOf(delegate), 0);
        assertEq(imd.balanceOf(vault), 7);
        assertEq(imd.balanceOf(burnSink), price / 2);
        assertEq(imd.balanceOf(payee), price - price / 2);
        _expectAgainReverts(delegate, vault, seatId, SeatPortraits.AlreadyMinted.selector);
        _expectDirectReverts(vault, seatId, true, SeatPortraits.AlreadyMinted.selector);
    }

    /// forge-config: default.fuzz.runs = 256
    function testFuzzRightsSpecificNeverCounts(bytes32 rights, uint256 scope) public {
        vm.assume(rights != bytes32(0));
        scope = bound(scope, 0, 2);
        _delegateRights(alice, hot, scope, 1999, rights, true);
        _expectFirstReverts(hot, alice, 1999, SeatPortraits.NotDelegate.selector);
    }

    /// forge-config: default.fuzz.runs = 256
    function testFuzzWrongVaultNotSeatHolder(address vault, uint256 scope) public {
        vm.assume(vault == address(0) || _okActor(vault));
        scope = bound(scope, 0, 2);
        if (vault != address(0)) _delegate(vault, hot, scope, 1999, true);
        _expectFirstReverts(hot, vault, 1999, SeatPortraits.NotSeatHolder.selector);
    }
}
