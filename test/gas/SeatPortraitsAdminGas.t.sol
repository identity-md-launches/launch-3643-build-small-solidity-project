// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {SeatPortraits} from "../../src/SeatPortraits.sol";
import {SeededGasMeter} from "./GasMeter.sol";

/// @notice Gas of `lowerPrice`, `burn` and the ownership functions. The test contract is the owner.
contract SeatPortraitsAdminGasTest is SeededGasMeter {
    address internal collection;

    function setUp() public override {
        super.setUp();
        collection = address(portraits);
    }

    function testGas_lowerPrice() public {
        Measured memory m = _send(
            "SeatPortraits|lowerPrice|owner lowers 2e18 to 1e18",
            address(this),
            collection,
            abi.encodeCall(SeatPortraits.lowerPrice, (1e18))
        );
        assertTrue(m.ok);
        assertEq(portraits.price(), 1e18);
    }

    function testGas_lowerPrice_toZero() public {
        Measured memory m = _send(
            "SeatPortraits|lowerPrice|owner lowers 2e18 to 0 (clears the slot)",
            address(this),
            collection,
            abi.encodeCall(SeatPortraits.lowerPrice, (0))
        );
        assertTrue(m.ok);
        assertEq(portraits.price(), 0);
    }

    function testGas_lowerPrice_revertsForNonOwner() public {
        _reverts(
            "SeatPortraits|lowerPrice|reverts Unauthorized (not the owner)",
            bob,
            collection,
            abi.encodeCall(SeatPortraits.lowerPrice, (1e18)),
            UNAUTHORIZED
        );
        assertEq(portraits.price(), DEFAULT_PRICE);
    }

    function testGas_lowerPrice_revertsWhenNotLower() public {
        _reverts(
            "SeatPortraits|lowerPrice|reverts PriceMustDecrease (same price)",
            address(this),
            collection,
            abi.encodeCall(SeatPortraits.lowerPrice, (DEFAULT_PRICE)),
            SeatPortraits.PriceMustDecrease.selector
        );
        assertEq(portraits.price(), DEFAULT_PRICE);
    }

    function testGas_burn() public {
        Measured memory m = _send(
            "SeatPortraits|burn|owner burns their only print (supply 2 to 1)",
            alice,
            collection,
            abi.encodeCall(SeatPortraits.burn, (1))
        );
        assertTrue(m.ok);
        assertEq(portraits.totalSupply(), 1);
        assertEq(portraits.balanceOf(alice), 0);
        assertTrue(portraits.hasMinted(1999, alice));
        assertEq(portraits.keeperCount(1999), 1);
        vm.expectRevert();
        portraits.ownerOf(1);
    }

    function testGas_burn_revertsForNonOwner() public {
        _reverts(
            "SeatPortraits|burn|reverts NotTokenOwner",
            bob,
            collection,
            abi.encodeCall(SeatPortraits.burn, (1)),
            SeatPortraits.NotTokenOwner.selector
        );
        assertEq(portraits.ownerOf(1), alice);
    }

    function testGas_burn_revertsForMissingToken() public {
        _reverts(
            "SeatPortraits|burn|reverts TokenDoesNotExist",
            alice,
            collection,
            abi.encodeCall(SeatPortraits.burn, (99)),
            TOKEN_DOES_NOT_EXIST
        );
        assertEq(portraits.totalSupply(), 2);
    }

    function testGas_transferOwnership() public {
        Measured memory m = _send(
            "SeatPortraits|transferOwnership|owner hands over to another address",
            address(this),
            collection,
            abi.encodeCall(SeatPortraits.transferOwnership, (bob))
        );
        assertTrue(m.ok);
        assertEq(portraits.owner(), bob);
    }

    function testGas_transferOwnership_revertsForNonOwner() public {
        _reverts(
            "SeatPortraits|transferOwnership|reverts Unauthorized (not the owner)",
            bob,
            collection,
            abi.encodeCall(SeatPortraits.transferOwnership, (bob)),
            UNAUTHORIZED
        );
        assertEq(portraits.owner(), address(this));
    }

    function testGas_renounceOwnership() public {
        Measured memory m = _send(
            "SeatPortraits|renounceOwnership|owner renounces (clears the slot)",
            address(this),
            collection,
            abi.encodeCall(SeatPortraits.renounceOwnership, ())
        );
        assertTrue(m.ok);
        assertEq(portraits.owner(), address(0));
    }

    function testGas_renounceOwnership_revertsForNonOwner() public {
        _reverts(
            "SeatPortraits|renounceOwnership|reverts Unauthorized (not the owner)",
            bob,
            collection,
            abi.encodeCall(SeatPortraits.renounceOwnership, ()),
            UNAUTHORIZED
        );
        assertEq(portraits.owner(), address(this));
    }

    function testGas_requestOwnershipHandover_alwaysReverts() public {
        _reverts(
            "SeatPortraits|requestOwnershipHandover|always reverts OwnershipHandoverDisabled",
            bob,
            collection,
            abi.encodeCall(SeatPortraits.requestOwnershipHandover, ()),
            SeatPortraits.OwnershipHandoverDisabled.selector
        );
    }

    function testGas_cancelOwnershipHandover_alwaysReverts() public {
        _reverts(
            "SeatPortraits|cancelOwnershipHandover|always reverts OwnershipHandoverDisabled",
            bob,
            collection,
            abi.encodeCall(SeatPortraits.cancelOwnershipHandover, ()),
            SeatPortraits.OwnershipHandoverDisabled.selector
        );
    }

    function testGas_completeOwnershipHandover_alwaysReverts() public {
        _reverts(
            "SeatPortraits|completeOwnershipHandover|always reverts OwnershipHandoverDisabled",
            address(this),
            collection,
            abi.encodeCall(SeatPortraits.completeOwnershipHandover, (bob)),
            SeatPortraits.OwnershipHandoverDisabled.selector
        );
        assertEq(portraits.owner(), address(this));
    }
}

/// @notice Gas of the ERC-721 transfer and approval entry points, which a soulbound print refuses.
contract SeatPortraitsSoulboundGasTest is SeededGasMeter {
    function _refused(string memory row, bytes memory data) internal {
        _reverts(row, alice, address(portraits), data, SeatPortraits.Soulbound.selector);
        assertEq(portraits.ownerOf(1), alice);
        assertEq(portraits.balanceOf(bob), 0);
    }

    function testGas_transferFrom_alwaysReverts() public {
        _refused(
            "SeatPortraits|transferFrom|always reverts Soulbound",
            abi.encodeWithSignature("transferFrom(address,address,uint256)", alice, bob, 1)
        );
    }

    function testGas_safeTransferFrom_alwaysReverts() public {
        _refused(
            "SeatPortraits|safeTransferFrom(address,address,uint256)|always reverts Soulbound",
            abi.encodeWithSignature("safeTransferFrom(address,address,uint256)", alice, bob, 1)
        );
    }

    function testGas_safeTransferFromWithData_alwaysReverts() public {
        _refused(
            "SeatPortraits|safeTransferFrom(address,address,uint256,bytes)|always reverts Soulbound",
            abi.encodeWithSignature("safeTransferFrom(address,address,uint256,bytes)", alice, bob, 1, "")
        );
    }

    function testGas_approve_alwaysReverts() public {
        _refused(
            "SeatPortraits|approve|always reverts Soulbound",
            abi.encodeWithSignature("approve(address,uint256)", bob, 1)
        );
        assertEq(portraits.getApproved(1), address(0));
    }

    function testGas_setApprovalForAll_alwaysReverts() public {
        _refused(
            "SeatPortraits|setApprovalForAll|always reverts Soulbound",
            abi.encodeWithSignature("setApprovalForAll(address,bool)", bob, true)
        );
        assertFalse(portraits.isApprovedForAll(alice, bob));
    }
}
