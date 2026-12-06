// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

// Imported so that both contracts are always compiled with this test: deployCode can only deploy
// code that is part of the same build, also when forge runs a filtered subset.
import {SeatPortraits} from "../../src/SeatPortraits.sol";
import {DelegateMintHandler} from "../SeatPortraitsDelegateInvariant.t.sol";
import {FrameGas} from "./GasMeter.sol";

/// @notice Gas of the public getters on the delegate suite's invariant handler.
/// @dev The handler's six actions are driven by the invariant run, and `forge test --gas-report`
///      gives their spread. Its getters are only read by assertions, so they are measured here.
///      Both contracts are deployed from the build's artifacts rather than with `new`, which keeps
///      their creation code out of this test contract.
contract DelegateMintHandlerGasTest is FrameGas {
    uint256 internal constant PRICE = 2e18;

    address internal handler;
    address internal collection;
    address internal seatContract;
    address internal token;
    address internal handlerOwner;
    address[5] internal walletList;

    function setUp() public {
        _detectIsolation();
        seatContract = makeAddr("identity");
        token = makeAddr("imd");
        handlerOwner = makeAddr("handlerOwner");
        collection = deployCode(
            "SeatPortraits.sol:SeatPortraits",
            abi.encode(
                seatContract,
                token,
                makeAddr("burnSink"),
                makeAddr("payee"),
                keccak256("art root"),
                "ar://abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQ/",
                "https://portraits.example/seats/",
                "Seat Keepers",
                "KEEPER",
                PRICE
            )
        );

        bytes32[15] memory tree;
        uint256[4] memory seatIds = [uint256(1998), 1999, 0, 1];
        walletList = [makeAddr("w0"), makeAddr("w1"), makeAddr("w2"), makeAddr("w3"), makeAddr("w4")];
        handler = deployCode(
            "SeatPortraitsDelegateInvariant.t.sol:DelegateMintHandler",
            abi.encode(collection, seatContract, token, tree, seatIds, walletList, handlerOwner, PRICE)
        );
        emit log_string(string.concat("SIZE|DelegateMintHandler|", vm.toString(handler.code.length), "|-"));
        assertLe(handler.code.length, EIP170_RUNTIME_LIMIT);
        assertEq(address(DelegateMintHandler(handler).portraits()), address(SeatPortraits(collection)));
    }

    function _address(string memory row, bytes memory data, address expected) internal {
        bytes memory ret = _read(string.concat("DelegateMintHandler|", row), handler, data);
        assertEq(abi.decode(ret, (address)), expected);
    }

    function _number(string memory row, bytes memory data, uint256 expected) internal {
        bytes memory ret = _read(string.concat("DelegateMintHandler|", row), handler, data);
        assertEq(abi.decode(ret, (uint256)), expected);
    }

    function testGas_DelegateMintHandler_portraits() public {
        _address("portraits|immutable", abi.encodeWithSignature("portraits()"), collection);
    }

    function testGas_DelegateMintHandler_identity() public {
        _address("identity|immutable", abi.encodeWithSignature("identity()"), seatContract);
    }

    function testGas_DelegateMintHandler_imd() public {
        _address("imd|immutable", abi.encodeWithSignature("imd()"), token);
    }

    function testGas_DelegateMintHandler_registry() public {
        _address(
            "registry|immutable", abi.encodeWithSignature("registry()"), 0x00000000000000447e69651d841bD8D104Bed493
        );
    }

    function testGas_DelegateMintHandler_owner() public {
        _address("owner|immutable", abi.encodeWithSignature("owner()"), handlerOwner);
    }

    function testGas_DelegateMintHandler_price() public {
        _number("price|1 slot", abi.encodeWithSignature("price()"), PRICE);
    }

    function testGas_DelegateMintHandler_seats() public {
        _number("seats|second of 4 seats", abi.encodeWithSignature("seats(uint256)", 1), 1999);
    }

    function testGas_DelegateMintHandler_seatAt() public {
        _number("seatAt|second of 4 seats", abi.encodeWithSignature("seatAt(uint256)", 1), 1999);
    }

    function testGas_DelegateMintHandler_wallets() public {
        _address("wallets|second of 5 wallets", abi.encodeWithSignature("wallets(uint256)", 1), walletList[1]);
    }

    function testGas_DelegateMintHandler_walletAt() public {
        _address("walletAt|second of 5 wallets", abi.encodeWithSignature("walletAt(uint256)", 1), walletList[1]);
    }
}
