# SeatPortraits

SeatPortraits is a soulbound ERC-721 art collection for identity.md seats 0–1999. The live supply starts at zero, grows by one per mint, and falls by one per burn. A single counter assigns token IDs starting at 1 across all seats.

## Minting and keeper history

- For a direct mint, the current `identity.ownerOf(seatId)` calls `mint` and pays the IMD price.
- For a delegated mint, the delegate calls `mintAsDelegate` with the vault address and pays the IMD price. The collection checks that the vault currently owns the seat and that delegate.xyz Registry V2 authorizes the caller for the vault’s whole wallet, the identity.md contract, or the specific seat. Rights-specific delegations do not count.
- A delegated mint sends the print to the vault, records the vault as keeper, and uses up the vault’s one print for that seat. The registry check happens at mint time only. Revoking the delegation or transferring the seat leaves the print with its existing owner. A seat transfer lets the new seat holder mint their own print. Only the print owner can burn it.
- A keeper’s number is their one-based position in the seat’s permanent mint history. The print owner can burn their print at any time. The history records every wallet that has minted, including those that later burned their prints. `keepersOf` returns the whole history, `keeperCount` returns its length, and the indexed `Kept` event supports off-chain indexing. `seatOf`, `keeperIndexOf`, `locked`, and `tokenURI` require a live print.
- Minting emits `Locked` and uses `_mint` so contract holders can receive their print without an ERC-721 receiver callback. ERC-721 transfers and approvals revert. [ERC-5192](https://eips.ethereum.org/EIPS/eip-5192)
- The contract charges the current `price` in IMD base units. It commits mint state before sending `price / 2` directly from the minter to `burnSink` and the rest directly to `payee`. The payee receives the extra base unit at an odd price. Both transfers and all mint state roll back if either transfer fails. The mint flow leaves both collection balances at zero. Unsolicited IMD transfers and forced ETH can leave funds stuck at the collection address.

## Art and mint page

The art publisher uploads a 2048 px `<seatId>.jpg` and a 512 px `<seatId>.webp` for every seat. Use the SHA-256 digests of the final uploaded file bytes to build the tree. Each seat appears once with the types `uint256`, `bytes32`, `bytes32`, in seat, JPEG, WebP order. The leaf is double hashed, and pairs are hashed in sorted order. [OpenZeppelin Standard Merkle Tree](https://github.com/OpenZeppelin/merkle-tree#standard-merkle-trees)

```solidity
keccak256(bytes.concat(keccak256(abi.encode(seatId, jpgSha256, webpSha256))))
```

The publisher provides the digests and proofs to the mint page and verifies the manifest paths and file contents before deployment. The contract verifies the submitted leaf against `artRoot`; image dimensions and file availability are the publisher’s responsibility. The first successful mint of a seat stores its two hashes permanently. For later mints, submit both hashes as zero and an empty proof. The mint page can use `isProven(seatId)` to select the correct form.

The mint page should display `DISCLAIMER`, collect the acknowledgement, and pass `keccak256(bytes(DISCLAIMER))` as `ack`. The caller approves the collection for the current IMD price and submits the proof inputs through either mint method. The UI should refresh the proof requirement if a competing first mint lands before submission.

`tokenURI` returns base64-encoded JSON containing the disclaimer, both Arweave links and their lowercase, `0x`-prefixed SHA-256 digests, the external URL, and numeric Seat and Keeper attributes. The deployer supplies JSON-safe base URI prefixes with any required trailing delimiter. Mints take only numeric or byte-valued inputs.

## Owner powers

- `lowerPrice(newPrice)` sets a strictly lower price and emits `PriceLowered`. Zero is allowed after deployment.
- `transferOwnership(newOwner)` hands control to a nonzero address.
- `renounceOwnership()` permanently ends administrative control. The last price continues to apply.

The constructor fixes the payment destinations and split, art root and URI prefixes, and collection name and symbol. Print owners control burns of their own prints.

## Deployment parameters

The Foundry entry point is `DeploySeatPortraits.run(Config)`. It uses the configured `owner` as the deployment signer, so the one creation transaction sets the owner. A direct constructor deployment takes the address that creates the contract as owner. The script has a direct local test that supplies the full tuple. [Deployment script](script/DeploySeatPortraits.s.sol)

| `Config` field in order | Value or source |
| --- | --- |
| `owner` | Deployment signer chosen by the operator. |
| `identity` | Ethereum identity.md ERC-721, `0x0000eC93127BAA929E58E97dd0095A2BFb38ec1D`. |
| `imd` | Ethereum IMD ERC-20, `0xD34a99Bc0f67aE1bbd63C660e6d0b0dd03E263B7` (18 decimals). |
| `burnSink` | Operator-supplied address where received IMD is intended to remain irrecoverable. |
| `payee` | Operator-supplied address for the remainder of each mint payment. |
| `artRoot` | Root of the Merkle tree over the 2,000 final image pairs. |
| `artBase` | Arweave manifest prefix of the form `ar://<manifest-id>/`. |
| `externalBase` | Portrait website prefix, including any delimiter before the decimal seat ID. |
| `name` | Collection name, for example `Seat Keepers`. |
| `symbol` | Collection symbol, for example `KEEPER`. |
| `initialPrice` | `2000000000000000000` for 2 IMD. |

Before deployment, the operator supplies and verifies the recipients, art commitment, URL prefixes, and signer, and confirms the input contracts on Ethereum. The identity contract must provide standard `ownerOf` behavior. Payment accounting assumes a conventional IMD transfer with the full amount credited to the recipient, including support for zero-amount transfers. The burn amount is the amount routed to `burnSink`, whose irrecoverability depends on the chosen address.

## Local checks and measurements

Foundry pins Solidity 0.8.26 and uses the Cancun EVM target with IR optimization and 200 optimizer runs. The tests use local mocks and an eight-seat Merkle tree. Solady and Forge Std are vendored as ordinary files with their licenses. [Solady v0.1.26](https://github.com/Vectorized/solady/tree/v0.1.26) · [Forge Std v1.9.7](https://github.com/foundry-rs/forge-std/tree/v1.9.7)

```sh
forge build
forge test
forge fmt --check
forge test --match-contract SeatPortraitsGasTest -vv
forge build --sizes
```

| Measurement | Result |
| --- | ---: |
| First mint of a seat | 262,775 gas |
| Mint of an already-proven seat | 198,137 gas |
| `tokenURI` | 70,978 gas |
| `SeatPortraits` runtime bytecode | 7,087 bytes |

Gas is measured around each call in Foundry 1.8.3, including the test caller’s ABI and call overhead and excluding transaction intrinsic gas. Both mint benchmarks use a four-digit seat ID, a first-time print owner, the 2 IMD price, and pre-existing balances at both destinations. The first mint uses a three-sibling test proof. Production proof length, token implementation, and storage state affect the measured gas.
