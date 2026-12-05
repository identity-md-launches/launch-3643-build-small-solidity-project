// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {DeploySeatPortraits} from "../../script/DeploySeatPortraits.s.sol";
import {SeatPortraits} from "../../src/SeatPortraits.sol";
import {ContractKeeper, HookIMD, ReentrantKeeper} from "../SeatPortraits.t.sol";
import {MockIdentity, MockIMD} from "../mocks/SeatPortraitMocks.sol";
import {FrameGas, GasMeter} from "./GasMeter.sol";

/// @notice Gas of the deploy script, run the way its own test runs it: configuration as arguments.
/// @dev This contract stays off the shared fixture on purpose. The script already carries the
///      collection's creation code, and a second copy from the fixture would push this test
///      contract itself past 24,576 bytes.
contract DeploySeatPortraitsGasTest is FrameGas {
    DeploySeatPortraits internal script;

    function setUp() public {
        _detectIsolation();
        script = new DeploySeatPortraits();
    }

    /// @dev Not makeAddr: that calls the cheatcode address, and the script's own first call to it
    ///      (vm.broadcast) would then be warm in one run mode and cold in the other.
    function _account(string memory label) internal pure returns (address) {
        return address(uint160(uint256(keccak256(bytes(label)))));
    }

    function testGas_run() public {
        // Same string lengths as the fixture, so the constructor fills the same number of slots.
        DeploySeatPortraits.Config memory config = DeploySeatPortraits.Config({
            owner: _account("owner"),
            identity: _account("identity"),
            imd: _account("imd"),
            burnSink: _account("burnSink"),
            payee: _account("payee"),
            artRoot: keccak256("art root"),
            artBase: "ar://abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQ/",
            externalBase: "https://portraits.example/seats/",
            name: "Seat Keepers",
            symbol: "KEEPER",
            initialPrice: 2e18
        });
        Measured memory m = _send(
            "DeploySeatPortraits|run|deploys SeatPortraits with the working configuration",
            address(this),
            address(script),
            abi.encodeCall(DeploySeatPortraits.run, (config))
        );

        assertTrue(m.ok);
        SeatPortraits deployed = abi.decode(m.ret, (SeatPortraits));
        assertEq(deployed.owner(), config.owner);
        assertEq(deployed.identity(), config.identity);
        assertEq(deployed.price(), config.initialPrice);
        assertEq(deployed.artRoot(), config.artRoot);

        uint256 scriptRuntime = address(script).code.length;
        uint256 deployedRuntime = address(deployed).code.length;
        emit log_string(string.concat("SIZE|DeploySeatPortraits|", vm.toString(scriptRuntime), "|-"));
        emit log_string(string.concat("SIZE|SeatPortraits (from the script)|", vm.toString(deployedRuntime), "|-"));
        assertLe(scriptRuntime, EIP170_RUNTIME_LIMIT);
        assertGt(deployedRuntime, 0);
        assertLe(deployedRuntime, EIP170_RUNTIME_LIMIT);
    }
}

/// @notice The limits the EVM puts on what can be deployed: 24,576 bytes of runtime code (EIP-170)
///         and 49,152 bytes of initcode (EIP-3860). A project can build and pass every test and
///         still be over them.
contract DeploymentSizeTest is GasMeter {
    function _constructorArgs() internal view returns (bytes memory) {
        return abi.encode(
            address(identity),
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
    }

    function testSize_SeatPortraits_fitsDeploymentLimits() public {
        uint256 runtime = address(portraits).code.length;
        uint256 initcode = type(SeatPortraits).creationCode.length + _constructorArgs().length;
        emit log_string(string.concat("SIZE|SeatPortraits|", vm.toString(runtime), "|", vm.toString(initcode)));
        // What the creation transaction pays for its payload before the constructor runs.
        emit log_string(string.concat(
                "INITCODE|SeatPortraits|",
                vm.toString(initcode),
                "|",
                vm.toString(_calldataGas(type(SeatPortraits).creationCode) + _calldataGas(_constructorArgs()))
            ));

        assertGt(runtime, 0);
        assertLe(runtime, EIP170_RUNTIME_LIMIT, "SeatPortraits runtime exceeds EIP-170");
        assertLe(initcode, EIP3860_INITCODE_LIMIT, "SeatPortraits initcode exceeds EIP-3860");
    }

    function testSize_supportContracts_fitDeploymentLimits() public {
        address[3] memory deployed = [address(identity), address(imd), address(new HookIMD())];
        string[3] memory names = ["MockIdentity", "MockIMD", "HookIMD"];
        for (uint256 i; i < deployed.length; ++i) {
            uint256 runtime = deployed[i].code.length;
            emit log_string(string.concat("SIZE|", names[i], "|", vm.toString(runtime), "|-"));
            assertGt(runtime, 0);
            assertLe(runtime, EIP170_RUNTIME_LIMIT, names[i]);
        }
    }
}

/// @notice Gas of the two mocks the suite stands on, so that their share of a mint is known.
contract MockContractsGasTest is GasMeter {
    address internal token;
    address internal seats;

    function setUp() public override {
        super.setUp();
        token = address(imd);
        seats = address(identity);
        // alice holds seats 0 and 1999 and 10 IMD, and has approved the collection for all of it.
        vm.prank(alice);
        imd.approve(bob, 3e18);
    }

    function testGas_MockIMD_mint() public {
        Measured memory m = _send(
            "MockIMD|mint|to a holder with a balance", address(this), token, abi.encodeCall(MockIMD.mint, (alice, 1e18))
        );
        assertTrue(m.ok);
        assertEq(imd.balanceOf(alice), BALANCE + 1e18);
    }

    function testGas_MockIMD_approve() public {
        Measured memory m = _send(
            "MockIMD|approve|first approval of a spender", alice, token, abi.encodeCall(MockIMD.approve, (payee, 1e18))
        );
        assertTrue(m.ok);
        assertEq(imd.allowance(alice, payee), 1e18);
    }

    function testGas_MockIMD_transfer() public {
        Measured memory m = _send(
            "MockIMD|transfer|to an empty account", alice, token, abi.encodeCall(MockIMD.transfer, (payee, 1e18))
        );
        assertTrue(m.ok);
        assertEq(imd.balanceOf(payee), 1e18);
    }

    function testGas_MockIMD_transferFrom() public {
        Measured memory m = _send(
            "MockIMD|transferFrom|part of an allowance, to an empty account",
            bob,
            token,
            abi.encodeCall(MockIMD.transferFrom, (alice, payee, 1e18))
        );
        assertTrue(m.ok);
        assertEq(imd.balanceOf(payee), 1e18);
        assertEq(imd.allowance(alice, bob), 2e18);
    }

    function testGas_MockIMD_balanceOf() public {
        bytes memory ret =
            _read("MockIMD|balanceOf|1 slot", token, abi.encodeWithSignature("balanceOf(address)", alice));
        assertEq(abi.decode(ret, (uint256)), BALANCE);
    }

    function testGas_MockIMD_allowance() public {
        bytes memory ret =
            _read("MockIMD|allowance|1 slot", token, abi.encodeWithSignature("allowance(address,address)", alice, bob));
        assertEq(abi.decode(ret, (uint256)), 3e18);
    }

    function testGas_MockIMD_decimals() public {
        bytes memory ret = _read("MockIMD|decimals|constant", token, abi.encodeWithSignature("decimals()"));
        assertEq(abi.decode(ret, (uint8)), 18);
    }

    function testGas_MockIdentity_mint() public {
        Measured memory m = _send(
            "MockIdentity|mint|new seat to a holder of two",
            address(this),
            seats,
            abi.encodeCall(MockIdentity.mint, (alice, 5))
        );
        assertTrue(m.ok);
        assertEq(identity.ownerOf(5), alice);
    }

    function testGas_MockIdentity_transferFrom() public {
        Measured memory m = _send(
            "MockIdentity|transferFrom|holder moves a seat to a wallet with none",
            alice,
            seats,
            abi.encodeWithSignature("transferFrom(address,address,uint256)", alice, bob, 0)
        );
        assertTrue(m.ok);
        assertEq(identity.ownerOf(0), bob);
    }

    function testGas_MockIdentity_safeTransferFrom() public {
        Measured memory m = _send(
            "MockIdentity|safeTransferFrom(address,address,uint256)|holder moves a seat to a wallet with none",
            alice,
            seats,
            abi.encodeWithSignature("safeTransferFrom(address,address,uint256)", alice, bob, 0)
        );
        assertTrue(m.ok);
        assertEq(identity.ownerOf(0), bob);
    }

    function testGas_MockIdentity_safeTransferFromWithData() public {
        Measured memory m = _send(
            "MockIdentity|safeTransferFrom(address,address,uint256,bytes)|holder moves a seat to a wallet with none",
            alice,
            seats,
            abi.encodeWithSignature("safeTransferFrom(address,address,uint256,bytes)", alice, bob, 0, "")
        );
        assertTrue(m.ok);
        assertEq(identity.ownerOf(0), bob);
    }

    function testGas_MockIdentity_approve() public {
        Measured memory m = _send(
            "MockIdentity|approve|holder approves one seat",
            alice,
            seats,
            abi.encodeWithSignature("approve(address,uint256)", bob, 0)
        );
        assertTrue(m.ok);
        assertEq(identity.getApproved(0), bob);
    }

    function testGas_MockIdentity_setApprovalForAll() public {
        Measured memory m = _send(
            "MockIdentity|setApprovalForAll|holder approves an operator",
            alice,
            seats,
            abi.encodeWithSignature("setApprovalForAll(address,bool)", bob, true)
        );
        assertTrue(m.ok);
        assertTrue(identity.isApprovedForAll(alice, bob));
    }

    function testGas_MockIdentity_ownerOf() public {
        bytes memory ret =
            _read("MockIdentity|ownerOf|minted seat", seats, abi.encodeWithSignature("ownerOf(uint256)", 0));
        assertEq(abi.decode(ret, (address)), alice);
    }

    function testGas_MockIdentity_balanceOf() public {
        bytes memory ret =
            _read("MockIdentity|balanceOf|holder of two", seats, abi.encodeWithSignature("balanceOf(address)", alice));
        assertEq(abi.decode(ret, (uint256)), 2);
    }

    function testGas_MockIdentity_getApproved() public {
        bytes memory ret =
            _read("MockIdentity|getApproved|minted seat", seats, abi.encodeWithSignature("getApproved(uint256)", 0));
        assertEq(abi.decode(ret, (address)), address(0));
    }

    function testGas_MockIdentity_isApprovedForAll() public {
        bytes memory ret = _read(
            "MockIdentity|isApprovedForAll|never approved",
            seats,
            abi.encodeWithSignature("isApprovedForAll(address,address)", alice, bob)
        );
        assertFalse(abi.decode(ret, (bool)));
    }

    function testGas_MockIdentity_name() public {
        bytes memory ret = _read("MockIdentity|name|constant", seats, abi.encodeWithSignature("name()"));
        assertEq(abi.decode(ret, (string)), "Mock Seats");
    }

    function testGas_MockIdentity_symbol() public {
        bytes memory ret = _read("MockIdentity|symbol|constant", seats, abi.encodeWithSignature("symbol()"));
        assertEq(abi.decode(ret, (string)), "SEAT");
    }

    function testGas_MockIdentity_tokenURI() public {
        bytes memory ret =
            _read("MockIdentity|tokenURI|minted seat", seats, abi.encodeWithSignature("tokenURI(uint256)", 0));
        assertEq(abi.decode(ret, (string)), "");
    }

    function testGas_MockIdentity_supportsInterface() public {
        bytes memory ret = _read(
            "MockIdentity|supportsInterface|ERC-721 id",
            seats,
            abi.encodeWithSignature("supportsInterface(bytes4)", bytes4(0x80ac58cd))
        );
        assertTrue(abi.decode(ret, (bool)));
    }
}

/// @notice Gas of the helper contracts the main suite deploys: a contract seat holder, a payment
///         token that calls its payer back, and a seat holder that re-enters from that callback.
contract TestHelperContractsGasTest is GasMeter {
    HookIMD internal hook;
    SeatPortraits internal hooked;
    ContractKeeper internal contractKeeper;
    ReentrantKeeper internal reentrant;

    function setUp() public override {
        super.setUp();
        hook = new HookIMD();
        hooked = new SeatPortraits(
            address(identity),
            address(hook),
            burnSink,
            payee,
            tree[0],
            ART_BASE,
            EXTERNAL_BASE,
            "Seat Keepers",
            "KEEPER",
            DEFAULT_PRICE
        );
        reentrant = new ReentrantKeeper(hooked, hook);
        contractKeeper = new ContractKeeper();

        hook.mint(alice, BALANCE);
        vm.prank(alice);
        hook.approve(bob, 3e18);
        hook.mint(address(reentrant), BALANCE);
        imd.mint(address(contractKeeper), BALANCE);
        _transferSeat(0, alice, address(contractKeeper));
        _transferSeat(1999, alice, address(reentrant));
    }

    function testGas_HookIMD_mint() public {
        Measured memory m = _send(
            "HookIMD|mint|to a holder with a balance",
            address(this),
            address(hook),
            abi.encodeCall(HookIMD.mint, (alice, 1e18))
        );
        assertTrue(m.ok);
        assertEq(hook.balanceOf(alice), BALANCE + 1e18);
    }

    function testGas_HookIMD_approve() public {
        Measured memory m = _send(
            "HookIMD|approve|first approval of a spender",
            alice,
            address(hook),
            abi.encodeCall(HookIMD.approve, (payee, 1e18))
        );
        assertTrue(m.ok);
        assertEq(hook.allowance(alice, payee), 1e18);
    }

    function testGas_HookIMD_transferFrom() public {
        Measured memory m = _send(
            "HookIMD|transferFrom|payer without code, part of an allowance, to an empty account",
            bob,
            address(hook),
            abi.encodeCall(HookIMD.transferFrom, (alice, payee, 1e18))
        );
        assertTrue(m.ok);
        assertEq(hook.balanceOf(payee), 1e18);
        assertEq(hook.allowance(alice, bob), 2e18);
    }

    function testGas_HookIMD_balanceOf() public {
        bytes memory ret =
            _read("HookIMD|balanceOf|1 slot", address(hook), abi.encodeWithSignature("balanceOf(address)", alice));
        assertEq(abi.decode(ret, (uint256)), BALANCE);
    }

    function testGas_HookIMD_allowance() public {
        bytes memory ret = _read(
            "HookIMD|allowance|1 slot", address(hook), abi.encodeWithSignature("allowance(address,address)", alice, bob)
        );
        assertEq(abi.decode(ret, (uint256)), 3e18);
    }

    function testGas_ContractKeeper_mintPortrait() public {
        (bytes32 jpg, bytes32 webp) = _hashesFor(0);
        Measured memory m = _send(
            "ContractKeeper|mintPortrait|approves, then first mint of the collection (seat 0)",
            address(this),
            address(contractKeeper),
            abi.encodeCall(ContractKeeper.mintPortrait, (portraits, imd, jpg, webp, _proofFor(tree, 0)))
        );
        assertTrue(m.ok);
        assertEq(portraits.ownerOf(abi.decode(m.ret, (uint256))), address(contractKeeper));
        _assertNoCustody(portraits, imd);
    }

    function testGas_ReentrantKeeper_mintPortrait() public {
        (bytes32 jpg, bytes32 webp) = _hashesFor(1999);
        bytes memory mintCall = abi.encodeCall(SeatPortraits.mint, (1999, jpg, webp, _proofFor(tree, 1999), ACK));
        Measured memory m = _send(
            "ReentrantKeeper|mintPortrait|first mint of the collection (seat 1999) with two refused re-entries",
            address(this),
            address(reentrant),
            abi.encodeCall(ReentrantKeeper.mintPortrait, (mintCall))
        );
        assertTrue(m.ok);
        assertEq(reentrant.attempts(), 2);
        assertEq(reentrant.successes(), 0);
        assertEq(reentrant.alreadyMintedReverts(), 2);
        assertEq(hooked.balanceOf(address(reentrant)), 1);
    }

    function testGas_ReentrantKeeper_onPay() public {
        Measured memory m = _send(
            "ReentrantKeeper|onPay|called directly with no stored mint call",
            address(this),
            address(reentrant),
            abi.encodeCall(ReentrantKeeper.onPay, ())
        );
        assertTrue(m.ok);
        assertEq(reentrant.attempts(), 1);
        assertEq(reentrant.successes(), 0);
    }

    function testGas_ReentrantKeeper_attempts() public {
        bytes memory ret =
            _read("ReentrantKeeper|attempts|1 slot", address(reentrant), abi.encodeWithSignature("attempts()"));
        assertEq(abi.decode(ret, (uint256)), 0);
    }

    function testGas_ReentrantKeeper_successes() public {
        bytes memory ret =
            _read("ReentrantKeeper|successes|1 slot", address(reentrant), abi.encodeWithSignature("successes()"));
        assertEq(abi.decode(ret, (uint256)), 0);
    }

    function testGas_ReentrantKeeper_alreadyMintedReverts() public {
        bytes memory ret = _read(
            "ReentrantKeeper|alreadyMintedReverts|1 slot",
            address(reentrant),
            abi.encodeWithSignature("alreadyMintedReverts()")
        );
        assertEq(abi.decode(ret, (uint256)), 0);
    }
}
