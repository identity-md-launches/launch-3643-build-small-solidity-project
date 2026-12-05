// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {Script} from "forge-std/Script.sol";
import {SeatPortraits} from "../src/SeatPortraits.sol";

contract DeploySeatPortraits is Script {
    error ZeroOwner();

    struct Config {
        address owner;
        address identity;
        address imd;
        address burnSink;
        address payee;
        bytes32 artRoot;
        string artBase;
        string externalBase;
        string name;
        string symbol;
        uint256 initialPrice;
    }

    function run(Config calldata config) external returns (SeatPortraits) {
        if (config.owner == address(0)) revert ZeroOwner();

        // Creating from the selected signer sets ownership in the same transaction.
        vm.broadcast(config.owner);
        return new SeatPortraits(
            config.identity,
            config.imd,
            config.burnSink,
            config.payee,
            config.artRoot,
            config.artBase,
            config.externalBase,
            config.name,
            config.symbol,
            config.initialPrice
        );
    }
}
