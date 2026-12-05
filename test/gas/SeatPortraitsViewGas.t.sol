// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Base64} from "solady/utils/Base64.sol";
import {SeededGasMeter} from "./GasMeter.sol";

/// @notice Gas of every read-only function of SeatPortraits, each from a cold start.
/// @dev Nobody pays for these in a transaction of their own. The figure is what an `eth_call`
///      spends, and what another contract would pay on top of the cold account access.
contract SeatPortraitsViewGasTest is SeededGasMeter {
    function _view(string memory fn, string memory scenario, bytes memory data) internal returns (bytes memory) {
        return _read(string.concat("SeatPortraits|", fn, "|", scenario), address(portraits), data);
    }

    function testGas_DISCLAIMER() public {
        bytes memory ret = _view("DISCLAIMER", "93-byte constant", abi.encodeWithSignature("DISCLAIMER()"));
        assertEq(abi.decode(ret, (string)), DISCLAIMER_TEXT);
    }

    function testGas_identity() public {
        bytes memory ret = _view("identity", "immutable", abi.encodeWithSignature("identity()"));
        assertEq(abi.decode(ret, (address)), address(identity));
    }

    function testGas_imd() public {
        bytes memory ret = _view("imd", "immutable", abi.encodeWithSignature("imd()"));
        assertEq(abi.decode(ret, (address)), address(imd));
    }

    function testGas_burnSink() public {
        bytes memory ret = _view("burnSink", "immutable", abi.encodeWithSignature("burnSink()"));
        assertEq(abi.decode(ret, (address)), burnSink);
    }

    function testGas_payee() public {
        bytes memory ret = _view("payee", "immutable", abi.encodeWithSignature("payee()"));
        assertEq(abi.decode(ret, (address)), payee);
    }

    function testGas_artRoot() public {
        bytes memory ret = _view("artRoot", "immutable", abi.encodeWithSignature("artRoot()"));
        assertEq(abi.decode(ret, (bytes32)), tree[0]);
    }

    function testGas_artBase() public {
        bytes memory ret = _view("artBase", "49-byte string, 3 slots", abi.encodeWithSignature("artBase()"));
        assertEq(abi.decode(ret, (string)), ART_BASE);
    }

    function testGas_externalBase() public {
        bytes memory ret = _view("externalBase", "32-byte string, 2 slots", abi.encodeWithSignature("externalBase()"));
        assertEq(abi.decode(ret, (string)), EXTERNAL_BASE);
    }

    function testGas_price() public {
        bytes memory ret = _view("price", "1 slot", abi.encodeWithSignature("price()"));
        assertEq(abi.decode(ret, (uint256)), DEFAULT_PRICE);
    }

    function testGas_totalSupply() public {
        bytes memory ret = _view("totalSupply", "1 slot", abi.encodeWithSignature("totalSupply()"));
        assertEq(abi.decode(ret, (uint256)), 2);
    }

    function testGas_isProven() public {
        bytes memory ret = _view("isProven", "proven seat", abi.encodeWithSignature("isProven(uint256)", 1999));
        assertTrue(abi.decode(ret, (bool)));
    }

    function testGas_hashesOf() public {
        bytes memory ret = _view("hashesOf", "proven seat, 2 slots", abi.encodeWithSignature("hashesOf(uint256)", 1999));
        (bytes32 jpg, bytes32 webp) = abi.decode(ret, (bytes32, bytes32));
        (bytes32 expectedJpg, bytes32 expectedWebp) = _hashesFor(1999);
        assertEq(jpg, expectedJpg);
        assertEq(webp, expectedWebp);
    }

    function testGas_keepersOf() public {
        bytes memory ret = _view("keepersOf", "seat with 1 keeper", abi.encodeWithSignature("keepersOf(uint256)", 1999));
        address[] memory keepers = abi.decode(ret, (address[]));
        assertEq(keepers.length, 1);
        assertEq(keepers[0], alice);
    }

    function testGas_keeperCount() public {
        bytes memory ret =
            _view("keeperCount", "seat with 1 keeper", abi.encodeWithSignature("keeperCount(uint256)", 1999));
        assertEq(abi.decode(ret, (uint256)), 1);
    }

    function testGas_hasMinted() public {
        bytes memory ret = _view(
            "hasMinted", "wallet that minted", abi.encodeWithSignature("hasMinted(uint256,address)", 1999, alice)
        );
        assertTrue(abi.decode(ret, (bool)));
    }

    function testGas_seatOf() public {
        bytes memory ret = _view("seatOf", "live print", abi.encodeWithSignature("seatOf(uint256)", 1));
        assertEq(abi.decode(ret, (uint256)), 1999);
    }

    function testGas_keeperIndexOf() public {
        bytes memory ret = _view("keeperIndexOf", "live print", abi.encodeWithSignature("keeperIndexOf(uint256)", 1));
        assertEq(abi.decode(ret, (uint256)), 1);
    }

    function testGas_name() public {
        bytes memory ret = _view("name", "12-byte string", abi.encodeWithSignature("name()"));
        assertEq(abi.decode(ret, (string)), "Seat Keepers");
    }

    function testGas_symbol() public {
        bytes memory ret = _view("symbol", "6-byte string", abi.encodeWithSignature("symbol()"));
        assertEq(abi.decode(ret, (string)), "KEEPER");
    }

    function testGas_tokenURI() public {
        bytes memory ret =
            _view("tokenURI", "seat 1999, keeper 1, 49-byte artBase", abi.encodeWithSignature("tokenURI(uint256)", 1));
        string memory uri = abi.decode(ret, (string));
        string memory prefix = "data:application/json;base64,";
        bytes memory encoded = new bytes(bytes(uri).length - bytes(prefix).length);
        for (uint256 i; i < encoded.length; ++i) {
            encoded[i] = bytes(uri)[bytes(prefix).length + i];
        }
        string memory json = string(Base64.decode(string(encoded)));
        assertEq(vm.parseJsonString(json, ".name"), "Seat 1999 portrait, keeper 1");
        assertEq(vm.parseJsonString(json, ".image"), string.concat(ART_BASE, "1999.jpg"));
        assertEq(vm.parseJsonString(json, ".image_small"), string.concat(ART_BASE, "1999.webp"));
        emit log_named_uint("tokenURI bytes returned", bytes(uri).length);
    }

    function testGas_locked() public {
        bytes memory ret = _view("locked", "live print", abi.encodeWithSignature("locked(uint256)", 1));
        assertTrue(abi.decode(ret, (bool)));
    }

    function testGas_supportsInterface() public {
        bytes memory ret = _view(
            "supportsInterface", "ERC-5192 id", abi.encodeWithSignature("supportsInterface(bytes4)", bytes4(0xb45a3c0e))
        );
        assertTrue(abi.decode(ret, (bool)));
    }

    function testGas_ownerOf() public {
        bytes memory ret = _view("ownerOf", "live print", abi.encodeWithSignature("ownerOf(uint256)", 1));
        assertEq(abi.decode(ret, (address)), alice);
    }

    function testGas_balanceOf() public {
        bytes memory ret =
            _view("balanceOf", "wallet with 1 print", abi.encodeWithSignature("balanceOf(address)", alice));
        assertEq(abi.decode(ret, (uint256)), 1);
    }

    function testGas_getApproved() public {
        bytes memory ret = _view("getApproved", "live print", abi.encodeWithSignature("getApproved(uint256)", 1));
        assertEq(abi.decode(ret, (address)), address(0));
    }

    function testGas_isApprovedForAll() public {
        bytes memory ret = _view(
            "isApprovedForAll",
            "never approved",
            abi.encodeWithSignature("isApprovedForAll(address,address)", alice, bob)
        );
        assertFalse(abi.decode(ret, (bool)));
    }

    function testGas_owner() public {
        bytes memory ret = _view("owner", "1 slot", abi.encodeWithSignature("owner()"));
        assertEq(abi.decode(ret, (address)), address(this));
    }

    function testGas_ownershipHandoverExpiresAt() public {
        bytes memory ret = _view(
            "ownershipHandoverExpiresAt",
            "never requested",
            abi.encodeWithSignature("ownershipHandoverExpiresAt(address)", bob)
        );
        assertEq(abi.decode(ret, (uint256)), 0);
    }
}
