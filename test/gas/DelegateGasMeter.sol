// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {SeatPortraits} from "../../src/SeatPortraits.sol";
// Imported so that the registry is always compiled with these tests: vm.getDeployedCode can only
// hand out code that is part of the same build, also when forge runs a filtered subset.
import {DelegateRegistry} from "../delegate-registry/DelegateRegistry.sol";
import {IDelegateRegistry} from "../delegate-registry/IDelegateRegistry.sol";
import {SeededGasMeter} from "./GasMeter.sol";

/// @notice The seeded collection plus the delegate.xyz registry and a set of hot wallets.
/// @dev The registry is the vendored v2 source under test/delegate-registry/, placed at the address
///      SeatPortraits.DELEGATE_REGISTRY names. Its runtime code is read from the build rather than
///      deployed with `new`, so the test contracts do not each carry 6,406 bytes of it.
///
///      After setUp, on top of SeededGasMeter (bob holds seats 1999, 1998 and 0 and owns no print;
///      alice owns a print of seat 1999 and no longer holds that seat):
///      - bob has delegated to hotAll (whole wallet), hotContract (the identity contract),
///        hotToken (seats 1998 and 1999 only) and to himself (whole wallet);
///      - bob has delegated his whole wallet to hotRights for the right "mint" only, and to
///        hotRevoked and then revoked it; broke has bob's whole wallet but has approved no IMD;
///      - alice has delegated her whole wallet to hotAll;
///      - stranger has IMD and an allowance and no delegation from anybody.
///      Every hot wallet except broke has 10 IMD and has approved the collection for it, so a
///      mint leaves its balance and allowance non-zero, as bob's are after a direct mint.
abstract contract DelegateGasMeter is SeededGasMeter {
    address internal constant REGISTRY = 0x00000000000000447e69651d841bD8D104Bed493;
    IDelegateRegistry internal constant registry = IDelegateRegistry(REGISTRY);
    bytes32 internal constant NO_RIGHTS = bytes32(0);

    address internal hotAll;
    address internal hotContract;
    address internal hotToken;
    address internal hotRights;
    address internal hotRevoked;
    address internal broke;
    address internal stranger;

    function setUp() public virtual override {
        super.setUp();
        assertEq(portraits.DELEGATE_REGISTRY(), REGISTRY);
        vm.etch(REGISTRY, vm.getDeployedCode("DelegateRegistry.sol:DelegateRegistry"));
        assertGt(REGISTRY.code.length, 0);

        hotAll = _payer("hotAll");
        hotContract = _payer("hotContract");
        hotToken = _payer("hotToken");
        hotRights = _payer("hotRights");
        hotRevoked = _payer("hotRevoked");
        stranger = _payer("stranger");
        broke = makeAddr("broke");
        imd.mint(broke, BALANCE);

        vm.startPrank(bob);
        registry.delegateAll(hotAll, NO_RIGHTS, true);
        registry.delegateContract(hotContract, address(identity), NO_RIGHTS, true);
        registry.delegateERC721(hotToken, address(identity), 1998, NO_RIGHTS, true);
        registry.delegateERC721(hotToken, address(identity), 1999, NO_RIGHTS, true);
        registry.delegateAll(bob, NO_RIGHTS, true);
        registry.delegateAll(hotRights, bytes32("mint"), true);
        registry.delegateAll(hotRevoked, NO_RIGHTS, true);
        registry.delegateAll(hotRevoked, NO_RIGHTS, false);
        registry.delegateAll(broke, NO_RIGHTS, true);
        vm.stopPrank();

        vm.prank(alice);
        registry.delegateAll(hotAll, NO_RIGHTS, true);
    }

    function _payer(string memory label) internal returns (address payer) {
        payer = makeAddr(label);
        imd.mint(payer, BALANCE);
        _approve(payer, BALANCE);
    }

    function _firstDelegated(address vault, uint256 seatId) internal view returns (bytes memory) {
        (bytes32 jpg, bytes32 webp) = _hashesFor(seatId);
        return abi.encodeCall(SeatPortraits.mintAsDelegate, (vault, seatId, jpg, webp, _proofFor(tree, seatId), ACK));
    }

    function _laterDelegated(address vault, uint256 seatId) internal pure returns (bytes memory) {
        return
            abi.encodeCall(SeatPortraits.mintAsDelegate, (vault, seatId, bytes32(0), bytes32(0), new bytes32[](0), ACK));
    }

    /// @dev What every delegated mint must leave behind: the print and the keeper entry are the
    ///      vault's, the price came from the delegate, and nothing of the vault's IMD moved.
    function _assertDelegatedPrint(
        SeatPortraits collection,
        Measured memory m,
        address delegate,
        address vault,
        uint256 seatId,
        uint256 keeperIndex
    ) internal view {
        assertTrue(m.ok, "delegated mint reverted");
        uint256 tokenId = abi.decode(m.ret, (uint256));
        assertEq(collection.ownerOf(tokenId), vault);
        assertEq(collection.seatOf(tokenId), seatId);
        assertEq(collection.keeperIndexOf(tokenId), keeperIndex);
        assertTrue(collection.hasMinted(seatId, vault));
        if (delegate != vault) {
            assertFalse(collection.hasMinted(seatId, delegate));
            assertEq(collection.balanceOf(delegate), 0);
            assertEq(imd.balanceOf(vault), BALANCE, "vault paid");
            assertEq(imd.allowance(vault, address(collection)), BALANCE, "vault allowance used");
        }
        assertEq(imd.balanceOf(delegate), BALANCE - DEFAULT_PRICE, "delegate did not pay the price");
        _assertNoCustody(collection, imd);
    }
}
