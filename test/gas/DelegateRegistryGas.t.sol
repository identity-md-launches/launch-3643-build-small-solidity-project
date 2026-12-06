// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {
    BadIdentity,
    EmptyReturnRegistry,
    ReentrantRegistry,
    RevertingRegistry,
    ShortReturnRegistry,
    ValueRegistry,
    WritingRegistry
} from "../SeatPortraitsDelegate.t.sol";
// Imported so that the registry is always compiled with these tests (see DelegateGasMeter.sol).
import {DelegateRegistry} from "../delegate-registry/DelegateRegistry.sol";
import {IDelegateRegistry} from "../delegate-registry/IDelegateRegistry.sol";
import {RegistryHashes} from "../delegate-registry/libraries/RegistryHashes.sol";
import {FrameGas} from "./GasMeter.sol";

/// @notice Gas of the vendored delegate.xyz registry (test/delegate-registry/), function by function.
/// @dev A delegated mint needs one registry transaction from the vault beforehand, and pays for one
///      registry read while it runs. These rows price both. The code measured is the v2 source the
///      suite vendors, compiled with this project's settings; the registry deployed on mainnet was
///      compiled with its own, so its figures differ slightly.
///
///      After setUp: `vault` and `hot` have never used the registry. `busy` has delegated its whole
///      wallet to hotAll, the `seats` contract to hotContract, seat 7 to hotToken, and an ERC-20
///      and an ERC-1155 amount of 5 to hotAmounts.
contract DelegateRegistryGasTest is FrameGas {
    address internal constant REGISTRY = 0x00000000000000447e69651d841bD8D104Bed493;
    IDelegateRegistry internal constant registry = IDelegateRegistry(REGISTRY);
    bytes32 internal constant NO_RIGHTS = bytes32(0);
    uint256 internal constant SEAT = 7;

    address internal seats;
    address internal vault;
    address internal hot;
    address internal busy;
    address internal hotAll;
    address internal hotContract;
    address internal hotToken;
    address internal hotAmounts;
    bytes32[] internal busyHashes;

    function setUp() public {
        _detectIsolation();
        vm.etch(REGISTRY, vm.getDeployedCode("DelegateRegistry.sol:DelegateRegistry"));

        seats = makeAddr("seats");
        vault = makeAddr("vault");
        hot = makeAddr("hot");
        busy = makeAddr("busy");
        hotAll = makeAddr("hotAll");
        hotContract = makeAddr("hotContract");
        hotToken = makeAddr("hotToken");
        hotAmounts = makeAddr("hotAmounts");

        vm.startPrank(busy);
        registry.delegateAll(hotAll, NO_RIGHTS, true);
        registry.delegateContract(hotContract, seats, NO_RIGHTS, true);
        registry.delegateERC721(hotToken, seats, SEAT, NO_RIGHTS, true);
        registry.delegateERC20(hotAmounts, seats, NO_RIGHTS, 5);
        registry.delegateERC1155(hotAmounts, seats, SEAT, NO_RIGHTS, 5);
        vm.stopPrank();
        busyHashes = registry.getOutgoingDelegationHashes(busy);
        assertEq(busyHashes.length, 5);
    }

    function _check(address to, address from) internal view returns (bool) {
        return registry.checkDelegateForERC721(to, from, seats, SEAT, NO_RIGHTS);
    }

    // ------------------------------------------------------------ what the vault sends

    function testGas_delegateAll() public {
        Measured memory m = _send(
            "DelegateRegistry|delegateAll|vault's first delegation, to a wallet that has none",
            vault,
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.delegateAll, (hot, NO_RIGHTS, true))
        );
        assertTrue(m.ok);
        assertTrue(_check(hot, vault));
    }

    function testGas_delegateContract() public {
        Measured memory m = _send(
            "DelegateRegistry|delegateContract|vault's first delegation, to a wallet that has none",
            vault,
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.delegateContract, (hot, seats, NO_RIGHTS, true))
        );
        assertTrue(m.ok);
        assertTrue(_check(hot, vault));
        assertFalse(registry.checkDelegateForAll(hot, vault, NO_RIGHTS));
    }

    function testGas_delegateERC721() public {
        Measured memory m = _send(
            "DelegateRegistry|delegateERC721|vault's first delegation, to a wallet that has none",
            vault,
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.delegateERC721, (hot, seats, SEAT, NO_RIGHTS, true))
        );
        assertTrue(m.ok);
        assertTrue(_check(hot, vault));
        assertFalse(registry.checkDelegateForContract(hot, vault, seats, NO_RIGHTS));
    }

    function testGas_delegateAll_laterDelegation() public {
        Measured memory m = _send(
            "DelegateRegistry|delegateAll|vault's sixth delegation, to a wallet that has none",
            busy,
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.delegateAll, (hot, NO_RIGHTS, true))
        );
        assertTrue(m.ok);
        assertTrue(_check(hot, busy));
    }

    function testGas_delegateAll_revoke() public {
        Measured memory m = _send(
            "DelegateRegistry|delegateAll|vault revokes",
            busy,
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.delegateAll, (hotAll, NO_RIGHTS, false))
        );
        assertTrue(m.ok);
        assertFalse(_check(hotAll, busy));
    }

    function testGas_delegateContract_revoke() public {
        Measured memory m = _send(
            "DelegateRegistry|delegateContract|vault revokes",
            busy,
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.delegateContract, (hotContract, seats, NO_RIGHTS, false))
        );
        assertTrue(m.ok);
        assertFalse(_check(hotContract, busy));
    }

    function testGas_delegateERC721_revoke() public {
        Measured memory m = _send(
            "DelegateRegistry|delegateERC721|vault revokes",
            busy,
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.delegateERC721, (hotToken, seats, SEAT, NO_RIGHTS, false))
        );
        assertTrue(m.ok);
        assertFalse(_check(hotToken, busy));
    }

    function testGas_delegateERC20() public {
        Measured memory m = _send(
            "DelegateRegistry|delegateERC20|vault's first delegation, amount 5 (not used by SeatPortraits)",
            vault,
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.delegateERC20, (hot, seats, NO_RIGHTS, 5))
        );
        assertTrue(m.ok);
        assertEq(registry.checkDelegateForERC20(hot, vault, seats, NO_RIGHTS), 5);
        assertFalse(_check(hot, vault));
    }

    function testGas_delegateERC1155() public {
        Measured memory m = _send(
            "DelegateRegistry|delegateERC1155|vault's first delegation, amount 5 (not used by SeatPortraits)",
            vault,
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.delegateERC1155, (hot, seats, SEAT, NO_RIGHTS, 5))
        );
        assertTrue(m.ok);
        assertEq(registry.checkDelegateForERC1155(hot, vault, seats, SEAT, NO_RIGHTS), 5);
        assertFalse(_check(hot, vault));
    }

    function testGas_multicall() public {
        bytes[] memory calls = new bytes[](2);
        calls[0] = abi.encodeCall(IDelegateRegistry.delegateERC721, (hot, seats, SEAT, NO_RIGHTS, true));
        calls[1] = abi.encodeCall(IDelegateRegistry.delegateERC721, (hot, seats, SEAT + 1, NO_RIGHTS, true));
        Measured memory m = _send(
            "DelegateRegistry|multicall|vault's first two delegations in one call (two seats by delegateERC721)",
            vault,
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.multicall, (calls))
        );
        assertTrue(m.ok);
        assertTrue(_check(hot, vault));
        assertTrue(registry.checkDelegateForERC721(hot, vault, seats, SEAT + 1, NO_RIGHTS));
        assertEq(registry.getOutgoingDelegationHashes(vault).length, 2);
    }

    function testGas_sweep() public {
        Measured memory m =
            _send("DelegateRegistry|sweep|registry holds no ETH", vault, REGISTRY, abi.encodeWithSignature("sweep()"));
        assertTrue(m.ok);
        assertEq(REGISTRY.balance, 0);
    }

    // ------------------------------------------------------------ what a mint reads

    function _checkERC721(string memory scenario, address to, bool expected) internal {
        bytes memory ret = _read(
            string.concat("DelegateRegistry|checkDelegateForERC721|", scenario),
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.checkDelegateForERC721, (to, busy, seats, SEAT, NO_RIGHTS))
        );
        assertEq(ret.length, 32);
        assertEq(abi.decode(ret, (uint256)), expected ? 1 : 0);
    }

    function testGas_checkDelegateForERC721_delegateAll() public {
        _checkERC721("empty rights, found at the wallet scope (1 slot read)", hotAll, true);
    }

    function testGas_checkDelegateForERC721_delegateContract() public {
        _checkERC721("empty rights, found at the contract scope (2 slots read)", hotContract, true);
    }

    function testGas_checkDelegateForERC721_delegateERC721() public {
        _checkERC721("empty rights, found at the token scope (3 slots read)", hotToken, true);
    }

    function testGas_checkDelegateForERC721_noDelegation() public {
        _checkERC721("empty rights, not found (3 slots read)", hot, false);
    }

    function testGas_checkDelegateForAll() public {
        bytes memory ret = _read(
            "DelegateRegistry|checkDelegateForAll|empty rights, found",
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.checkDelegateForAll, (hotAll, busy, NO_RIGHTS))
        );
        assertTrue(abi.decode(ret, (bool)));
    }

    function testGas_checkDelegateForContract() public {
        bytes memory ret = _read(
            "DelegateRegistry|checkDelegateForContract|empty rights, found at the contract scope",
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.checkDelegateForContract, (hotContract, busy, seats, NO_RIGHTS))
        );
        assertTrue(abi.decode(ret, (bool)));
    }

    function testGas_checkDelegateForERC20() public {
        bytes memory ret = _read(
            "DelegateRegistry|checkDelegateForERC20|empty rights, amount 5 found",
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.checkDelegateForERC20, (hotAmounts, busy, seats, NO_RIGHTS))
        );
        assertEq(abi.decode(ret, (uint256)), 5);
    }

    function testGas_checkDelegateForERC1155() public {
        bytes memory ret = _read(
            "DelegateRegistry|checkDelegateForERC1155|empty rights, amount 5 found",
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.checkDelegateForERC1155, (hotAmounts, busy, seats, SEAT, NO_RIGHTS))
        );
        assertEq(abi.decode(ret, (uint256)), 5);
    }

    // ------------------------------------------------------------ enumeration and raw reads

    function testGas_getIncomingDelegations() public {
        bytes memory ret = _read(
            "DelegateRegistry|getIncomingDelegations|wallet with 2 incoming delegations",
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.getIncomingDelegations, (hotAmounts))
        );
        assertEq(abi.decode(ret, (IDelegateRegistry.Delegation[])).length, 2);
    }

    function testGas_getOutgoingDelegations() public {
        bytes memory ret = _read(
            "DelegateRegistry|getOutgoingDelegations|vault with 5 outgoing delegations",
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.getOutgoingDelegations, (busy))
        );
        assertEq(abi.decode(ret, (IDelegateRegistry.Delegation[])).length, 5);
    }

    function testGas_getIncomingDelegationHashes() public {
        bytes memory ret = _read(
            "DelegateRegistry|getIncomingDelegationHashes|wallet with 2 incoming delegations",
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.getIncomingDelegationHashes, (hotAmounts))
        );
        assertEq(abi.decode(ret, (bytes32[])).length, 2);
    }

    function testGas_getOutgoingDelegationHashes() public {
        bytes memory ret = _read(
            "DelegateRegistry|getOutgoingDelegationHashes|vault with 5 outgoing delegations",
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.getOutgoingDelegationHashes, (busy))
        );
        assertEq(abi.decode(ret, (bytes32[])).length, 5);
    }

    function testGas_getDelegationsFromHashes() public {
        bytes32[] memory hashes = busyHashes;
        bytes memory ret = _read(
            "DelegateRegistry|getDelegationsFromHashes|5 live hashes",
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.getDelegationsFromHashes, (hashes))
        );
        IDelegateRegistry.Delegation[] memory found = abi.decode(ret, (IDelegateRegistry.Delegation[]));
        assertEq(found.length, 5);
        assertEq(found[0].from, busy);
        assertEq(found[0].to, hotAll);
    }

    function testGas_readSlot() public {
        bytes memory ret = _read(
            "DelegateRegistry|readSlot|first slot of a live delegation",
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.readSlot, (RegistryHashes.allLocation(busy, NO_RIGHTS, hotAll)))
        );
        assertNotEq(abi.decode(ret, (bytes32)), bytes32(0));
    }

    function testGas_readSlots() public {
        bytes32[] memory locations = new bytes32[](2);
        locations[0] = RegistryHashes.allLocation(busy, NO_RIGHTS, hotAll);
        locations[1] = RegistryHashes.contractLocation(busy, NO_RIGHTS, hotContract, seats);
        bytes memory ret = _read(
            "DelegateRegistry|readSlots|first slots of 2 live delegations",
            REGISTRY,
            abi.encodeCall(IDelegateRegistry.readSlots, (locations))
        );
        bytes32[] memory contents = abi.decode(ret, (bytes32[]));
        assertEq(contents.length, 2);
        assertNotEq(contents[0], bytes32(0));
        assertNotEq(contents[1], bytes32(0));
    }

    function testGas_supportsInterface() public {
        bytes memory ret = _read(
            "DelegateRegistry|supportsInterface|IDelegateRegistry id",
            REGISTRY,
            abi.encodeWithSignature("supportsInterface(bytes4)", type(IDelegateRegistry).interfaceId)
        );
        assertTrue(abi.decode(ret, (bool)));
    }
}

/// @notice Gas and size of the broken registries and the broken identity contract the delegate
///         suite uses to prove the gate fails closed.
contract DelegateStandInsGasTest is FrameGas {
    address internal constant REGISTRY = 0x00000000000000447e69651d841bD8D104Bed493;

    RevertingRegistry internal reverting;
    EmptyReturnRegistry internal emptyReturn;
    ShortReturnRegistry internal shortReturn;
    ValueRegistry internal valueTwo;
    WritingRegistry internal writing;
    ReentrantRegistry internal reentrant;
    BadIdentity internal badIdentity;
    address internal caller;
    bytes internal query;

    function setUp() public {
        _detectIsolation();
        reverting = new RevertingRegistry();
        emptyReturn = new EmptyReturnRegistry();
        shortReturn = new ShortReturnRegistry();
        valueTwo = new ValueRegistry();
        writing = new WritingRegistry();
        reentrant = new ReentrantRegistry();
        badIdentity = new BadIdentity();
        caller = makeAddr("collection");
        query = abi.encodeCall(
            IDelegateRegistry.checkDelegateForERC721,
            (makeAddr("hot"), makeAddr("vault"), makeAddr("seats"), 7, bytes32(0))
        );
        badIdentity.set(2, makeAddr("vault"));
    }

    function testSize_delegateSupportContracts_fitDeploymentLimits() public {
        uint256 registrySize = vm.getDeployedCode("DelegateRegistry.sol:DelegateRegistry").length;
        emit log_string(string.concat("SIZE|DelegateRegistry|", vm.toString(registrySize), "|-"));
        assertGt(registrySize, 0);
        assertLe(registrySize, EIP170_RUNTIME_LIMIT, "DelegateRegistry");

        address[7] memory deployed = [
            address(reverting),
            address(emptyReturn),
            address(shortReturn),
            address(valueTwo),
            address(writing),
            address(reentrant),
            address(badIdentity)
        ];
        string[7] memory names = [
            "RevertingRegistry",
            "EmptyReturnRegistry",
            "ShortReturnRegistry",
            "ValueRegistry",
            "WritingRegistry",
            "ReentrantRegistry",
            "BadIdentity"
        ];
        for (uint256 i; i < deployed.length; ++i) {
            uint256 runtime = deployed[i].code.length;
            emit log_string(string.concat("SIZE|", names[i], "|", vm.toString(runtime), "|-"));
            assertGt(runtime, 0);
            assertLe(runtime, EIP170_RUNTIME_LIMIT, names[i]);
        }
    }

    function testGas_RevertingRegistry_fallback() public {
        Measured memory m = _send(
            "RevertingRegistry|fallback|asked checkDelegateForERC721, reverts", caller, address(reverting), query
        );
        assertFalse(m.ok);
    }

    function testGas_EmptyReturnRegistry_fallback() public {
        Measured memory m = _send(
            "EmptyReturnRegistry|fallback|asked checkDelegateForERC721, returns 0 bytes",
            caller,
            address(emptyReturn),
            query
        );
        assertTrue(m.ok);
        assertEq(m.ret.length, 0);
    }

    function testGas_ShortReturnRegistry_fallback() public {
        Measured memory m = _send(
            "ShortReturnRegistry|fallback|asked checkDelegateForERC721, returns 31 bytes",
            caller,
            address(shortReturn),
            query
        );
        assertTrue(m.ok);
        assertEq(m.ret.length, 31);
    }

    function testGas_ValueRegistry_fallback() public {
        Measured memory m = _send(
            "ValueRegistry|fallback|asked checkDelegateForERC721, returns the word 2", caller, address(valueTwo), query
        );
        assertTrue(m.ok);
        assertEq(abi.decode(m.ret, (uint256)), 2);
    }

    function testGas_WritingRegistry_checkDelegateForERC721() public {
        Measured memory m = _send(
            "WritingRegistry|checkDelegateForERC721|first call (writes its counter, then true)",
            caller,
            address(writing),
            query
        );
        assertTrue(m.ok);
        assertTrue(abi.decode(m.ret, (bool)));
        assertEq(writing.calls(), 1);
    }

    function testGas_WritingRegistry_calls() public {
        bytes memory ret = _read("WritingRegistry|calls|1 slot", address(writing), abi.encodeWithSignature("calls()"));
        assertEq(abi.decode(ret, (uint256)), 0);
    }

    function testGas_ReentrantRegistry_arm() public {
        bytes memory payload = hex"deadbeef";
        Measured memory m = _send(
            "ReentrantRegistry|arm|stores a target and a 4-byte payload",
            caller,
            address(reentrant),
            abi.encodeWithSignature("arm(address,bytes)", address(reverting), payload)
        );
        assertTrue(m.ok);
        assertEq(address(reentrant.target()), address(reverting));
        assertEq(reentrant.payload(), payload);
    }

    function testGas_ReentrantRegistry_checkDelegateForERC721() public {
        Measured memory m = _send(
            "ReentrantRegistry|checkDelegateForERC721|not armed: calls address zero, which succeeds, so answers false",
            caller,
            address(reentrant),
            query
        );
        assertTrue(m.ok);
        assertFalse(abi.decode(m.ret, (bool)));
    }

    function testGas_ReentrantRegistry_target() public {
        bytes memory ret =
            _read("ReentrantRegistry|target|1 slot", address(reentrant), abi.encodeWithSignature("target()"));
        assertEq(abi.decode(ret, (address)), address(0));
    }

    function testGas_ReentrantRegistry_payload() public {
        bytes memory ret =
            _read("ReentrantRegistry|payload|empty bytes", address(reentrant), abi.encodeWithSignature("payload()"));
        assertEq(abi.decode(ret, (bytes)).length, 0);
    }

    function testGas_ReentrantRegistry_lastReentryOk() public {
        bytes memory ret = _read(
            "ReentrantRegistry|lastReentryOk|1 slot", address(reentrant), abi.encodeWithSignature("lastReentryOk()")
        );
        assertFalse(abi.decode(ret, (bool)));
    }

    function testGas_BadIdentity_set() public {
        Measured memory m = _send(
            "BadIdentity|set|changes mode and holder",
            caller,
            address(badIdentity),
            abi.encodeWithSignature("set(uint256,address)", 1, caller)
        );
        assertTrue(m.ok);
        assertEq(badIdentity.mode(), 1);
        assertEq(badIdentity.holder(), caller);
    }

    function testGas_BadIdentity_ownerOf() public {
        bytes memory ret = _read(
            "BadIdentity|ownerOf|mode 2: holder with a dirty upper bit",
            address(badIdentity),
            abi.encodeWithSignature("ownerOf(uint256)", 7)
        );
        assertEq(ret.length, 32);
        assertEq(abi.decode(ret, (uint256)), uint256(uint160(makeAddr("vault"))) | (1 << 160));
    }

    function testGas_BadIdentity_mode() public {
        bytes memory ret = _read("BadIdentity|mode|1 slot", address(badIdentity), abi.encodeWithSignature("mode()"));
        assertEq(abi.decode(ret, (uint256)), 2);
    }

    function testGas_BadIdentity_holder() public {
        bytes memory ret = _read("BadIdentity|holder|1 slot", address(badIdentity), abi.encodeWithSignature("holder()"));
        assertEq(abi.decode(ret, (address)), makeAddr("vault"));
    }
}
