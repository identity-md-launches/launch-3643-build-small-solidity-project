// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {VmSafe} from "forge-std/Vm.sol";
import {SeatPortraitsFixture} from "../SeatPortraitsFixture.sol";

/// @notice Measures one call per test and prints a row that reports/gas.md is built from.
/// @dev A Foundry test starts with every account and slot cold, as a transaction does, and each
///      call it makes warms what it touches. So a test here makes the measured call first and
///      asserts afterwards; anything the call needs is arranged in setUp.
///
///      Row format: `GAS|contract|function|scenario|execution|refund|transaction`.
///      - execution: gas used inside the callee's frame, before refunds. It leaves out the 21,000
///        base cost and the calldata cost of a transaction.
///      - refund: what the frame earned back for clearing storage, capped at a fifth of the
///        transaction's gas (EIP-3529).
///      - transaction: 21,000 + calldata + execution - refund, and never under the EIP-7623
///        calldata floor. It is what an externally owned account pays for sending the call
///        directly. Views print "-" for both.
///
///      Forge can run each top-level call as its own transaction (`isolate`), and then the frame
///      gas it reports already contains the 21,000 and the calldata. `_detectIsolation` finds out
///      which mode is on, so the rows are the same either way.
abstract contract FrameGas is Test {
    uint256 internal constant EIP170_RUNTIME_LIMIT = 24_576;
    uint256 internal constant EIP3860_INITCODE_LIMIT = 49_152;

    bytes4 internal constant TRANSFER_FROM_FAILED = 0x7939f424; // SafeTransferLib.TransferFromFailed()
    bytes4 internal constant UNAUTHORIZED = 0x82b42900; // Ownable.Unauthorized()
    bytes4 internal constant TOKEN_DOES_NOT_EXIST = 0xceea21b6; // ERC721.TokenDoesNotExist()

    struct Measured {
        bool ok;
        bytes ret;
        uint256 execution;
        uint256 refund;
        uint256 transaction;
    }

    bool private _isolated;

    function _detectIsolation() internal {
        // A call to an address with no code runs nothing: any gas it reports is transaction overhead.
        (bool ok,) = address(uint160(uint256(keccak256("gas meter isolation probe")))).call("");
        assertTrue(ok);
        _isolated = _lastFrame().gasTotalUsed >= 21_000;
    }

    function _send(string memory row, address from, address target, bytes memory data)
        internal
        returns (Measured memory m)
    {
        bool isolated = _isolated;
        // A script broadcasts for itself and refuses to run under a prank.
        if (from != address(this)) vm.prank(from);
        (m.ok, m.ret) = target.call(data);
        VmSafe.Gas memory used = _lastFrame();

        uint256 intrinsic = 21_000 + _calldataGas(data);
        uint256 gross = isolated ? used.gasTotalUsed : intrinsic + used.gasTotalUsed;
        m.execution = gross - intrinsic;
        m.refund = used.gasRefunded > 0 ? uint256(uint64(used.gasRefunded)) : 0;
        if (m.refund > gross / 5) m.refund = gross / 5;
        // EIP-7623: 10 gas per token, a zero byte being one token and any other byte four.
        uint256 floor = 21_000 + (_calldataGas(data) * 5) / 2;
        m.transaction = gross - m.refund < floor ? floor : gross - m.refund;

        emit log_string(string.concat(
                "GAS|", row, "|", vm.toString(m.execution), "|", vm.toString(m.refund), "|", vm.toString(m.transaction)
            ));
    }

    function _reverts(string memory row, address from, address target, bytes memory data, bytes4 selector) internal {
        Measured memory m = _send(row, from, target, data);
        assertFalse(m.ok, "call did not revert");
        assertEq(bytes4(m.ret), selector, "reverted with another error");
    }

    function _read(string memory row, address target, bytes memory data) internal returns (bytes memory ret) {
        bool ok;
        (ok, ret) = target.staticcall(data);
        uint256 execution = _lastFrame().gasTotalUsed;
        assertTrue(ok, "view reverted");
        emit log_string(string.concat("GAS|", row, "|", vm.toString(execution), "|-|-"));
    }

    /// @dev `lastCallGas` is deprecated in favour of `lastFrameGas`, which the vendored forge-std
    ///      does not declare yet. Ask for the new one and fall back for a forge that lacks it.
    function _lastFrame() internal view returns (VmSafe.Gas memory used) {
        (bool ok, bytes memory ret) = address(vm).staticcall(abi.encodeWithSignature("lastFrameGas()"));
        if (ok && ret.length >= 160) return abi.decode(ret, (VmSafe.Gas));
        return vm.lastCallGas();
    }

    function _calldataGas(bytes memory data) internal pure returns (uint256 total) {
        for (uint256 i; i < data.length; ++i) {
            total += data[i] == 0 ? 4 : 16;
        }
    }

    function _selector(Measured memory m) internal pure returns (bytes4) {
        return bytes4(m.ret);
    }
}

/// @notice The meter on top of the suite's fixture: mocks, an eight-seat tree and a fresh collection.
abstract contract GasMeter is SeatPortraitsFixture, FrameGas {
    function setUp() public virtual override {
        super.setUp();
        _detectIsolation();
    }
}

/// @notice The state most measurements start from: a collection that has already sold prints.
/// @dev After setUp: token 1 is alice's print of seat 1999 (keeper 1) and token 2 is dave's print
///      of seat 3 (keeper 1), so the counters, both payment destinations and the supply are
///      non-zero, as they are for every mint but the collection's first. bob holds seats 1999, 1998
///      and 0 and owns no print; alice holds seat 1997; carol holds seat 1996 and has IMD but has
///      approved nothing.
abstract contract SeededGasMeter is GasMeter {
    address internal carol;
    address internal dave;

    function setUp() public virtual override {
        super.setUp();
        carol = makeAddr("carol");
        dave = makeAddr("dave");

        identity.mint(dave, 3);
        imd.mint(dave, BALANCE);
        _approve(dave, BALANCE);
        _mintFirst(1999, alice);
        _mintFirst(3, dave);

        _transferSeat(1999, alice, bob);
        _transferSeat(0, alice, bob);
        identity.mint(bob, 1998);
        identity.mint(alice, 1997);
        identity.mint(carol, 1996);
        imd.mint(carol, BALANCE);
    }
}
