// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Test} from "forge-std/Test.sol";
import {DeploySeatPortraits} from "../script/DeploySeatPortraits.s.sol";
import {SeatPortraits} from "../src/SeatPortraits.sol";

contract DeploySeatPortraitsTest is Test {
    DeploySeatPortraits private _script;
    DeploySeatPortraits.Config private _config;

    function setUp() public {
        _script = new DeploySeatPortraits();
        _config = DeploySeatPortraits.Config({
            owner: makeAddr("script signer"),
            identity: makeAddr("identity for constructor test"),
            imd: makeAddr("imd for constructor test"),
            burnSink: makeAddr("sink for constructor test"),
            payee: makeAddr("payee for constructor test"),
            artRoot: keccak256("script fixture merkle root"),
            artBase: "ar://manifest/",
            externalBase: "https://portraits.example/seats/",
            name: "Script Test Portraits",
            symbol: "STP",
            initialPrice: 2e18
        });
    }

    function testDeployScriptUsesArgumentsAndExplicitOwner() public {
        DeploySeatPortraits.Config memory config = _config;
        assertNotEq(address(this), config.owner);
        SeatPortraits deployed = _script.run(config);

        assertEq(deployed.owner(), config.owner);
        assertEq(deployed.identity(), config.identity);
        assertEq(deployed.imd(), config.imd);
        assertEq(deployed.burnSink(), config.burnSink);
        assertEq(deployed.payee(), config.payee);
        assertEq(deployed.artRoot(), config.artRoot);
        assertEq(deployed.artBase(), config.artBase);
        assertEq(deployed.externalBase(), config.externalBase);
        assertEq(deployed.name(), config.name);
        assertEq(deployed.symbol(), config.symbol);
        assertEq(deployed.price(), config.initialPrice);
        assertEq(deployed.totalSupply(), 0);
        assertEq(address(deployed).balance, 0);

        vm.prank(config.owner);
        deployed.lowerPrice(1);
        assertEq(deployed.price(), 1);
    }

    function testDeployScriptRejectsZeroOwner() public {
        DeploySeatPortraits.Config memory config = _config;
        config.owner = address(0);
        vm.expectRevert(DeploySeatPortraits.ZeroOwner.selector);
        _script.run(config);
    }

    function testConstructorRejectsEveryZeroAddress() public {
        DeploySeatPortraits.Config memory config = _config;
        config.identity = address(0);
        vm.expectRevert(SeatPortraits.ZeroAddress.selector);
        _script.run(config);

        config = _config;
        config.imd = address(0);
        vm.expectRevert(SeatPortraits.ZeroAddress.selector);
        _script.run(config);

        config = _config;
        config.burnSink = address(0);
        vm.expectRevert(SeatPortraits.ZeroAddress.selector);
        _script.run(config);

        config = _config;
        config.payee = address(0);
        vm.expectRevert(SeatPortraits.ZeroAddress.selector);
        _script.run(config);
    }

    function testConstructorRejectsZeroRootAndEmptyArtBaseAndZeroPrice() public {
        DeploySeatPortraits.Config memory config = _config;
        config.artRoot = bytes32(0);
        vm.expectRevert(SeatPortraits.ZeroArtRoot.selector);
        _script.run(config);

        config = _config;
        config.artBase = "";
        vm.expectRevert(SeatPortraits.EmptyArtBase.selector);
        _script.run(config);

        config = _config;
        config.initialPrice = 0;
        vm.expectRevert(SeatPortraits.ZeroInitialPrice.selector);
        _script.run(config);
    }

    function testConstructorRejectsPayingTheCollectionItself() public {
        DeploySeatPortraits.Config memory config = _config;
        config.payee = vm.computeCreateAddress(config.owner, vm.getNonce(config.owner));
        vm.expectRevert(SeatPortraits.InvalidPaymentRecipient.selector);
        _script.run(config);

        config = _config;
        config.burnSink = vm.computeCreateAddress(config.owner, vm.getNonce(config.owner));
        vm.expectRevert(SeatPortraits.InvalidPaymentRecipient.selector);
        _script.run(config);
    }
}
