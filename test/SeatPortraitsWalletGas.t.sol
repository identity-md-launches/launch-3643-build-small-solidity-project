// SPDX-License-Identifier: MIT
pragma solidity 0.8.26;

import {SeatPortraits} from "../src/SeatPortraits.sol";
import {SeatPortraitsFixture} from "./SeatPortraitsFixture.sol";
import {WalletGas} from "./properties/WalletGas.sol";

contract SeatPortraitsWalletGasTest is SeatPortraitsFixture, WalletGas {
    function testFirstMintDoesSameWorkAtWalletGas() public {
        (bytes32 jpg, bytes32 webp) = _hashesFor(1999);
        bytes32[] memory proof = _proofFor(tree, 1999);

        assertSameAtWalletGas(
            alice, address(portraits), abi.encodeCall(SeatPortraits.mint, (1999, jpg, webp, proof, ACK))
        );
    }

    function testAlreadyProvenMintDoesSameWorkAtWalletGas() public {
        _mintFirst(1999, alice);
        _transferSeat(1999, alice, bob);

        assertSameAtWalletGas(
            bob,
            address(portraits),
            abi.encodeCall(SeatPortraits.mint, (1999, bytes32(0), bytes32(0), new bytes32[](0), ACK))
        );
    }
}
