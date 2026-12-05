# SeatPortraits: gas and size report

This report measures the accepted implementation as it stands. No contract, script or configuration file was changed; the work added tests under `test/gas/`, wrote `.gas-snapshot`, and wrote this file.

| Headline | Result |
| --- | ---: |
| `SeatPortraits` runtime bytecode | 7,087 bytes (17,489 under the 24,576 limit) |
| First mint of a seat, 11-sibling proof as on a 2,000-seat tree | 262,072 gas per transaction |
| First mint of a seat, 3-sibling test proof | 257,044 gas per transaction |
| Mint of an already-proven seat | 192,622 gas per transaction |
| `tokenURI` call | 65,223 gas |
| Contracts over 24,576 bytes | 2 (both are test contracts, see Defects) |

The mint figures include what the mock IMD token charges for two `transferFrom` calls. The real IMD is a different contract and will charge something else; section 4 separates the two.

## 1. Defects

### D1. 2 contracts exceed the 24,576-byte deployed-size limit

| Contract | Source | Runtime bytes | Over the limit by |
| --- | --- | ---: | ---: |
| `SeatPortraitsTest` | `test/SeatPortraits.t.sol` | 63,407 | 38,831 |
| `SeatPortraitsInvariantTest` | `test/SeatPortraitsInvariant.t.sol` | 25,056 | 480 |

Both are Foundry test contracts written by earlier contributors. The EVM would refuse to deploy either one (EIP-170). They run only because `forge test` lifts the limit for test contracts.

- **Effect on the product:** none. Neither is ever deployed, and `SeatPortraits` itself is well inside the limit.
- **Effect on the project:** `forge build --sizes` leaves test contracts out of its table and exits 0, so nothing flags them. The suite cannot run on a tool or chain that enforces the limit.
- **Not fixed here:** bringing them under the limit means splitting accepted test files, which is outside this job. It is recorded in `.imd-findings.json`.
- **Fix:** split `SeatPortraitsTest` into at least three contracts and move a few hundred bytes out of `SeatPortraitsInvariantTest`.

Every test contract added by this job is under the limit; the largest is TestHelperContractsGasTest at 23,713 bytes.

### D2. The README mint figures include transaction overhead that the README says is excluded

The README reports 262,775 gas for a first mint and 198,137 for an already-proven mint, "excluding transaction intrinsic gas". Those two numbers reproduce only when forge runs each call as its own transaction (`isolate = true`, which is the effective setting on the measuring machine although `foundry.toml` does not set it). In that mode they include the 21,000 base cost and the calldata cost.

| `SeatPortraitsGasTest` output | `isolate` on | `isolate` off (`FOUNDRY_ISOLATE=false`) |
| --- | ---: | ---: |
| first mint | 262,775 | 238,207 |
| already-proven mint | 198,137 | 175,885 |
| tokenURI | 70,978 | 70,978 |

The contract is not affected; the documented numbers are. The README also measures a 3-sibling proof, while a tree over 2,000 seats gives 10 or 11 siblings (5,028 gas more per first mint, section 4). The README is outside the paths this job may change, so this is recorded in `.imd-findings.json`.

## 2. Method

- Foundry 1.8.3, solc 0.8.26, via-IR, optimizer 200 runs, EVM target cancun, as pinned in `foundry.toml`.
- Fuzz seed `0x258a7c604e4ecf43d19d496a3e7246017ed6d715704735aece7ae6334e9f2cb7` for the whole suite and for `.gas-snapshot`.
- Each row in sections 4 to 6 comes from one test in `test/gas/` that makes the measured call first, from a cold start, and asserts the result afterwards. Tests are named for the function they measure, for example `testGas_mint_firstMintOfSeat`.
- **Execution** is the gas used inside the called contract, before refunds. It leaves out the 21,000 base cost and the calldata cost.
- **Refund** is what the call earns back for clearing storage, capped at a fifth of the transaction (EIP-3529).
- **Transaction** is 21,000 + calldata + execution − refund, and never less than the EIP-7623 calldata floor. It is what a wallet pays for sending the call directly. Views have no transaction figure.
- The rows were produced with `isolate` on and again with `FOUNDRY_ISOLATE=false`; all of them are identical in both modes. `.gas-snapshot` holds whole-test totals, which do depend on the mode; it was written with the machine default (`isolate` on) and `forge snapshot --check` passes against it.
- The suite is 146 tests in 18 suites, all passing in both modes.

## 3. Contract sizes

Sizes are read from the build artifacts after `forge clean && forge build`. `forge build --sizes` prints the same numbers for the six contracts it lists. Limits: 24,576 bytes of runtime code (EIP-170) and 49,152 bytes of initcode (EIP-3860).

### Project contracts

| Contract | Source | Role | Runtime bytes | Initcode bytes | Runtime margin | Status |
| --- | --- | --- | ---: | ---: | ---: | --- |
| `SeatPortraits` | `src/SeatPortraits.sol` | deployable | 7,087 | 9,137 | 17,489 | ok |
| `DeploySeatPortraits` | `script/DeploySeatPortraits.s.sol` | deploy script (runs in forge, not deployed) | 10,017 | 10,060 | 14,559 | ok |
| `MockIdentity` | `test/mocks/SeatPortraitMocks.sol` | test mock or helper | 2,149 | 2,175 | 22,427 | ok |
| `ReentrantKeeper` | `test/SeatPortraits.t.sol` | test mock or helper | 1,430 | 1,725 | 23,146 | ok |
| `MockIMD` | `test/mocks/SeatPortraitMocks.sol` | test mock or helper | 994 | 1,020 | 23,582 | ok |
| `ContractKeeper` | `test/SeatPortraits.t.sol` | test mock or helper | 827 | 853 | 23,749 | ok |
| `HookIMD` | `test/SeatPortraits.t.sol` | test mock or helper | 792 | 818 | 23,784 | ok |
| `SeatPortraitsHandler` | `test/SeatPortraitsInvariant.t.sol` | invariant handler | 11,507 | 11,976 | 13,069 | ok |
| `SeatPortraitsTest` | `test/SeatPortraits.t.sol` | test contract | 63,407 | 63,459 | −38,831 | **over the limit (D1)** |
| `SeatPortraitsInvariantTest` | `test/SeatPortraitsInvariant.t.sol` | test contract | 25,056 | 25,108 | −480 | **over the limit (D1)** |
| `TestHelperContractsGasTest` | `test/gas/SupportContractsGas.t.sol` | test contract | 23,713 | 23,765 | 863 | ok |
| `SeatPortraitsAdminGasTest` | `test/gas/SeatPortraitsAdminGas.t.sol` | test contract | 23,039 | 23,091 | 1,537 | ok |
| `SeatPortraitsViewGasTest` | `test/gas/SeatPortraitsViewGas.t.sol` | test contract | 22,510 | 22,562 | 2,066 | ok |
| `DeploySeatPortraitsTest` | `test/DeploySeatPortraits.t.sol` | test contract | 22,468 | 22,520 | 2,108 | ok |
| `SeatPortraitsMintRevertGasTest` | `test/gas/SeatPortraitsMintGas.t.sol` | test contract | 21,711 | 21,763 | 2,865 | ok |
| `SeatPortraitsWalletGasTest` | `test/SeatPortraitsWalletGas.t.sol` | test contract | 20,963 | 21,015 | 3,613 | ok |
| `MockContractsGasTest` | `test/gas/SupportContractsGas.t.sol` | test contract | 19,276 | 19,328 | 5,300 | ok |
| `SeatPortraitsMintGasTest` | `test/gas/SeatPortraitsMintGas.t.sol` | test contract | 18,771 | 18,823 | 5,805 | ok |
| `SeatPortraitsSoulboundGasTest` | `test/gas/SeatPortraitsAdminGas.t.sol` | test contract | 18,362 | 18,414 | 6,214 | ok |
| `SeatPortraitsFullTreeGasTest` | `test/gas/SeatPortraitsScalingGas.t.sol` | test contract | 17,974 | 18,026 | 6,602 | ok |
| `DeploySeatPortraitsGasTest` | `test/gas/SupportContractsGas.t.sol` | test contract | 17,928 | 17,980 | 6,648 | ok |
| `SeatPortraitsKeeperHistoryGasTest` | `test/gas/SeatPortraitsScalingGas.t.sol` | test contract | 17,882 | 17,934 | 6,694 | ok |
| `SeatPortraitsFreeTokenMintGasTest` | `test/gas/SeatPortraitsScalingGas.t.sol` | test contract | 17,379 | 17,431 | 7,197 | ok |
| `DeploymentSizeTest` | `test/gas/SupportContractsGas.t.sol` | test contract | 14,606 | 14,658 | 9,970 | ok |
| `SeatPortraitsFirstEverMintGasTest` | `test/gas/SeatPortraitsScalingGas.t.sol` | test contract | 14,336 | 14,388 | 10,240 | ok |
| `SeatPortraitsGasTest` | `test/SeatPortraitsGas.t.sol` | test contract | 13,958 | 14,010 | 10,618 | ok |

`SeatPortraits` initcode is 9,137 bytes without constructor arguments and 9,745 bytes with the working configuration, 39,407 under the initcode limit. `DeploymentSizeTest` asserts both limits on the deployed instance, so a later change that breaks either one fails `forge test`.

### Vendored libraries with bytecode

These are internal libraries. Their code is inlined into the contracts that use them and they are never deployed on their own.

| Contract | Source | Runtime bytes | Initcode bytes |
| --- | --- | ---: | ---: |
| `StdConstants` | `lib/forge-std/src/StdConstants.sol` | 57 | 85 |
| `stdError` | `lib/forge-std/src/StdError.sol` | 759 | 789 |
| `stdJson` | `lib/forge-std/src/StdJson.sol` | 57 | 85 |
| `stdMath` | `lib/forge-std/src/StdMath.sol` | 57 | 85 |
| `stdStorage` | `lib/forge-std/src/StdStorage.sol` | 57 | 85 |
| `stdStorageSafe` | `lib/forge-std/src/StdStorage.sol` | 57 | 85 |
| `StdStyle` | `lib/forge-std/src/StdStyle.sol` | 57 | 85 |
| `stdToml` | `lib/forge-std/src/StdToml.sol` | 57 | 85 |
| `console` | `lib/forge-std/src/console.sol` | 57 | 85 |
| `safeconsole` | `lib/forge-std/src/safeconsole.sol` | 57 | 85 |
| `Base64` | `lib/solady/src/utils/Base64.sol` | 57 | 85 |
| `LibBytes` | `lib/solady/src/utils/LibBytes.sol` | 57 | 85 |
| `LibString` | `lib/solady/src/utils/LibString.sol` | 57 | 85 |
| `MerkleProofLib` | `lib/solady/src/utils/MerkleProofLib.sol` | 57 | 85 |
| `SafeTransferLib` | `lib/solady/src/utils/SafeTransferLib.sol` | 57 | 85 |

### Contracts with no bytecode

Interfaces and abstract contracts compile to nothing and have a deployed size of 0 bytes: `CommonBase`, `ERC721`, `FrameGas`, `GasMeter`, `IERC5192`, `IMulticall3`, `IPayHook`, `ISeatIdentity`, `Ownable`, `Script`, `ScriptBase`, `SeatArtFixture`, `SeatPortraitsFixture`, `SeededGasMeter`, `StdAssertions`, `StdChains`, `StdCheats`, `StdCheatsSafe`, `StdInvariant`, `StdUtils`, `Test`, `TestBase`, `Vm`, `VmSafe`, `WalletGas`.

## 4. `SeatPortraits`: gas per public function

The ABI has 41 functions. Every one has at least one row below; the script that builds this report fails if one is missing.

### Functions that change state

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `mint` | first mint of the collection (seat 1999, 3-sibling proof, empty IMD destinations) | 300,876 | 0 | 325,444 |
| `mint` | first mint of a seat (seat 7, 11-sibling proof from a 2,000-seat tree, minter's first print) | 233,468 | 0 | 262,072 |
| `mint` | first mint of a seat (seat 1998, 10-sibling proof from a 2,000-seat tree, minter's first print) | 233,344 | 0 | 261,484 |
| `mint` | first mint of a seat (seat 1998, 3-sibling proof, minter's first print) | 232,476 | 0 | 257,044 |
| `mint` | first mint of a seat (seat 1997, 3-sibling proof, minter already holds a print) | 215,376 | 0 | 239,932 |
| `mint` | first mint of seat 0 (3-sibling proof, minter's first print) | 212,576 | 0 | 237,120 |
| `mint` | first mint of a seat (seat 1998, 3-sibling proof) with a token whose transferFrom costs nothing | 206,196 | 0 | 230,764 |
| `mint` | mint of an already-proven seat (seat 1999, keeper 2, minter's first print) | 170,370 | 0 | 192,622 |
| `mint` | mint of an already-proven seat (seat 0, keeper 51, minter's first print) | 150,470 | 0 | 172,698 |
| `mint` | mint of an already-proven seat (seat 1999, keeper 2) with a token whose transferFrom costs nothing | 144,090 | 0 | 166,342 |
| `burn` | owner burns their only print (supply 2 to 1) | 25,348 | 9,310 | 37,242 |
| `lowerPrice` | owner lowers 2e18 to 0 (clears the slot) | 8,755 | 4,800 | 25,147 |
| `lowerPrice` | owner lowers 2e18 to 1e18 | 8,755 | 0 | 30,019 |
| `transferOwnership` | owner hands over to another address | 7,745 | 0 | 29,177 |
| `renounceOwnership` | owner renounces (clears the slot) | 7,256 | 4,800 | 23,520 |

The constructor is not callable after deployment; section 5 gives the creation cost.

### Calls that revert

What a failed transaction costs the sender. The eight entry points marked "always reverts" can never succeed: five ERC-721 transfer and approval functions and three ownership-handover functions.

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `mint` | reverts TransferFromFailed (first mint, no IMD allowance) | 208,570 | 0 | 233,114 |
| `mint` | reverts InvalidArtProof (wrong jpg hash, 3-sibling proof) | 12,011 | 0 | 36,579 |
| `mint` | reverts UnexpectedArtProof (hashes and proof on a proven seat) | 11,164 | 0 | 35,732 |
| `mint` | reverts NotSeatHolder (valid proof, another wallet's seat) | 8,912 | 0 | 33,480 |
| `mint` | reverts NotSeatHolder (identity.ownerOf reverts for the seat) | 8,794 | 0 | 33,326 |
| `mint` | reverts AlreadyMinted (keeper 1 of seat 1999 again) | 3,231 | 0 | 25,483 |
| `mint` | reverts InvalidAcknowledgement | 961 | 0 | 29,920 |
| `mint` | reverts SeatOutOfRange (seat 2000) | 677 | 0 | 24,130 |
| `burn` | reverts NotTokenOwner | 2,764 | 0 | 23,968 |
| `burn` | reverts TokenDoesNotExist | 2,708 | 0 | 23,912 |
| `lowerPrice` | reverts PriceMustDecrease (same price) | 4,559 | 0 | 25,823 |
| `lowerPrice` | reverts Unauthorized (not the owner) | 2,414 | 0 | 23,678 |
| `transferOwnership` | reverts Unauthorized (not the owner) | 3,185 | 0 | 24,617 |
| `renounceOwnership` | reverts Unauthorized (not the owner) | 2,737 | 0 | 23,801 |
| `approve` | always reverts Soulbound | 311 | 0 | 22,430 |
| `cancelOwnershipHandover` | always reverts OwnershipHandoverDisabled | 511 | 0 | 21,575 |
| `completeOwnershipHandover` | always reverts OwnershipHandoverDisabled | 993 | 0 | 22,425 |
| `requestOwnershipHandover` | always reverts OwnershipHandoverDisabled | 357 | 0 | 21,421 |
| `safeTransferFrom(address,address,uint256)` | always reverts Soulbound | 574 | 0 | 23,350 |
| `safeTransferFrom(address,address,uint256,bytes)` | always reverts Soulbound | 1,036 | 0 | 24,020 |
| `setApprovalForAll` | always reverts Soulbound | 819 | 0 | 22,430 |
| `transferFrom` | always reverts Soulbound | 464 | 0 | 23,350 |

### Views

Nobody pays for these in a transaction of their own. The figure is what an `eth_call` spends, or what another contract would pay on top of the 2,600 cold account access.

| Function | Scenario | Gas |
| --- | --- | ---: |
| `artBase` | 49-byte string, 3 slots | 7,147 |
| `artRoot` | immutable | 409 |
| `balanceOf` | wallet with 1 print | 2,846 |
| `burnSink` | immutable | 452 |
| `DISCLAIMER` | 93-byte constant | 1,316 |
| `externalBase` | 32-byte string, 2 slots | 5,370 |
| `getApproved` | live print | 4,572 |
| `hashesOf` | proven seat, 2 slots | 5,210 |
| `hasMinted` | wallet that minted | 2,521 |
| `identity` | immutable | 408 |
| `imd` | immutable | 870 |
| `isApprovedForAll` | never approved | 3,214 |
| `isProven` | proven seat | 2,501 |
| `keeperCount` | seat with 1 keeper | 3,001 |
| `keeperCount` | seat with 50 keepers | 3,001 |
| `keeperIndexOf` | live print | 7,664 |
| `keepersOf` | seat with 1 keeper | 5,464 |
| `keepersOf` | seat with 50 keepers | 118,529 |
| `locked` | live print | 2,967 |
| `name` | 12-byte string | 2,832 |
| `owner` | 1 slot | 2,759 |
| `ownerOf` | live print | 2,810 |
| `ownershipHandoverExpiresAt` | never requested | 3,252 |
| `payee` | immutable | 760 |
| `price` | 1 slot | 2,798 |
| `seatOf` | live print | 5,241 |
| `supportsInterface` | ERC-5192 id | 269 |
| `symbol` | 6-byte string | 3,272 |
| `tokenURI` | seat 0, keeper 50 of 50 | 64,232 |
| `tokenURI` | seat 1999, keeper 1, 49-byte artBase | 65,223 |
| `totalSupply` | 1 slot | 2,402 |

### `forge test --gas-report` across the whole suite

For comparison: every call the 146 tests make to `SeatPortraits`, including the fuzz and invariant runs. With `isolate` on, each non-view figure here includes the 21,000 base cost and calldata, and the minimum is usually a reverting call. The `mint` minimum of 0 comes from `SeatPortraitsWalletGasTest`, whose search calls `mint` with gas limits too low to start; without that contract the minimum is 22,917.

| Function | Min | Avg | Median | Max | Calls |
| --- | ---: | ---: | ---: | ---: | ---: |
| `DISCLAIMER` | 1,316 | 1,316 | 1,316 | 1,316 | 4 |
| `approve` | 21,883 | 21,883 | 21,883 | 21,883 | 2 |
| `artBase` | 2,766 | 4,956 | 4,956 | 7,147 | 2 |
| `artRoot` | 409 | 409 | 409 | 409 | 3 |
| `balanceOf` | 2,846 | 2,846 | 2,846 | 2,846 | 15 |
| `burn` | 23,912 | 45,057 | 43,752 | 46,552 | 1,870 |
| `burnSink` | 452 | 452 | 452 | 452 | 2 |
| `cancelOwnershipHandover` | 21,575 | 21,575 | 21,575 | 21,575 | 2 |
| `completeOwnershipHandover` | 22,425 | 22,425 | 22,425 | 22,425 | 2 |
| `externalBase` | 5,370 | 5,370 | 5,370 | 5,370 | 2 |
| `getApproved` | 4,572 | 4,572 | 4,572 | 4,572 | 3 |
| `hasMinted` | 2,521 | 2,521 | 2,521 | 2,521 | 294 |
| `hashesOf` | 5,210 | 5,210 | 5,210 | 5,210 | 17 |
| `identity` | 408 | 408 | 408 | 408 | 3 |
| `imd` | 870 | 870 | 870 | 870 | 2 |
| `isApprovedForAll` | 3,214 | 3,214 | 3,214 | 3,214 | 3 |
| `isProven` | 2,501 | 2,501 | 2,501 | 2,501 | 36 |
| `keeperCount` | 1,001 | 2,876 | 3,001 | 3,001 | 32 |
| `keeperIndexOf` | 3,236 | 6,882 | 7,664 | 7,664 | 17 |
| `keepersOf` | 3,157 | 10,005 | 5,464 | 118,529 | 23 |
| `locked` | 2,963 | 2,965 | 2,965 | 2,967 | 6 |
| `lowerPrice` | 23,606 | 29,937 | 29,959 | 30,043 | 1,685 |
| `mint` | 0 | 103,571 | 25,483 | 325,444 | 6,424 |
| `name` | 2,832 | 2,832 | 2,832 | 2,832 | 2 |
| `owner` | 2,759 | 2,759 | 2,759 | 2,759 | 11 |
| `ownerOf` | 2,774 | 2,807 | 2,810 | 2,810 | 304 |
| `ownershipHandoverExpiresAt` | 3,252 | 3,252 | 3,252 | 3,252 | 1 |
| `payee` | 760 | 760 | 760 | 760 | 2 |
| `price` | 2,798 | 2,798 | 2,798 | 2,798 | 13 |
| `renounceOwnership` | 21,667 | 25,181 | 23,801 | 28,320 | 5 |
| `requestOwnershipHandover` | 21,421 | 21,421 | 21,421 | 21,421 | 2 |
| `safeTransferFrom(address,address,uint256)` | 22,514 | 22,514 | 22,514 | 22,514 | 2 |
| `safeTransferFrom(address,address,uint256,bytes)` | 23,244 | 23,326 | 23,326 | 23,408 | 2 |
| `seatOf` | 3,076 | 5,216 | 5,241 | 5,241 | 265 |
| `setApprovalForAll` | 819 | 11,605 | 11,605 | 22,391 | 2 |
| `supportsInterface` | 269 | 310 | 331 | 331 | 6 |
| `symbol` | 3,272 | 3,272 | 3,272 | 3,272 | 2 |
| `tokenURI` | 3,038 | 44,027 | 64,153 | 65,223 | 9 |
| `totalSupply` | 2,402 | 2,402 | 2,402 | 2,402 | 34 |
| `transferFrom` | 22,404 | 22,404 | 22,404 | 22,404 | 2 |
| `transferOwnership` | 22,483 | 26,237 | 24,617 | 29,177 | 7 |

## 5. Other contracts: gas per public function

### `DeploySeatPortraits` (deploy script)

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `run` | deploys SeatPortraits with the working configuration | 1,663,361 | 0 | 1,690,089 |

`run` is executed by forge on the operator's machine, so nobody pays this figure as such. It bounds the creation transaction: the script's frame holds the CREATE, the constructor and the code deposit.

| Creation of `SeatPortraits`, working configuration | Gas |
| --- | ---: |
| Base cost of a transaction | 21,000 |
| Calldata for 9,745 bytes of initcode and arguments | 146,932 |
| Script frame: CREATE, constructor, code deposit | 1,663,361 |
| **Creation transaction, upper estimate** | **1,831,293** |

Of the script frame, 1,417,400 gas is the code deposit (7,087 bytes at 200 gas each), which is 85% of it. The script's only other public function is the `IS_SCRIPT` constant inherited from forge-std. Nothing was deployed or broadcast to any chain.

### `MockIMD` (test stand-in for IMD)

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `approve` | first approval of a spender | 24,283 | 0 | 45,915 |
| `mint` | to a holder with a balance | 7,218 | 0 | 28,850 |
| `transfer` | to an empty account | 29,628 | 0 | 51,260 |
| `transferFrom` | part of an allowance, to an empty account | 35,058 | 0 | 57,058 |
| `allowance` | 1 slot | 2,694 | – | – |
| `balanceOf` | 1 slot | 2,485 | – | – |
| `decimals` | constant | 189 | – | – |

### `MockIdentity` (test stand-in for identity.md)

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `approve` | holder approves one seat | 26,534 | 0 | 48,094 |
| `mint` | new seat to a holder of two | 29,544 | 0 | 51,116 |
| `safeTransferFrom(address,address,uint256)` | holder moves a seat to a wallet with none | 39,525 | 0 | 61,453 |
| `safeTransferFrom(address,address,uint256,bytes)` | holder moves a seat to a wallet with none | 39,778 | 0 | 61,974 |
| `setApprovalForAll` | holder approves an operator | 24,425 | 0 | 45,997 |
| `transferFrom` | holder moves a seat to a wallet with none | 36,853 | 0 | 58,781 |
| `balanceOf` | holder of two | 2,590 | – | – |
| `getApproved` | minted seat | 4,536 | – | – |
| `isApprovedForAll` | never approved | 2,757 | – | – |
| `name` | constant | 460 | – | – |
| `ownerOf` | minted seat | 2,531 | – | – |
| `supportsInterface` | ERC-721 id | 246 | – | – |
| `symbol` | constant | 636 | – | – |
| `tokenURI` | minted seat | 2,877 | – | – |

### `HookIMD` (test token that calls its payer back)

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `approve` | first approval of a spender | 22,473 | 0 | 44,105 |
| `mint` | to a holder with a balance | 5,398 | 0 | 27,030 |
| `transferFrom` | payer without code, part of an allowance, to an empty account | 35,573 | 0 | 57,573 |
| `allowance` | 1 slot | 2,643 | – | – |
| `balanceOf` | 1 slot | 2,474 | – | – |

### `ContractKeeper` (test seat holder that is a contract)

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `mintPortrait` | approves, then first mint of the collection (seat 0) | 307,571 | 19,900 | 312,311 |

### `ReentrantKeeper` (test seat holder that re-enters)

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `mintPortrait` | first mint of the collection (seat 1999) with two refused re-entries | 641,304 | 39,800 | 626,540 |
| `onPay` | called directly with no stored mint call | 50,123 | 14,237 | 56,950 |
| `alreadyMintedReverts` | 1 slot | 2,326 | – | – |
| `attempts` | 1 slot | 2,270 | – | – |
| `successes` | 1 slot | 2,304 | – | – |

### `SeatPortraitsHandler` (invariant handler)

The handler is driven by the invariant run, so its figures are the `forge test --gas-report` spread over that run rather than single calls. Its other public functions are inherited from forge-std.

| Function | Min | Avg | Median | Max | Calls |
| --- | ---: | ---: | ---: | ---: | ---: |
| `assertHistory` | 239,380 | 239,380 | 239,380 | 239,380 | 1 |
| `assertPayments` | 71,073 | 71,073 | 71,073 | 71,073 | 1 |
| `burnAsPrintOwner` | 2,434 | 26,042 | 2,434 | 77,027 | 5,483 |
| `lowerPrice` | 2,314 | 13,243 | 2,314 | 38,642 | 5,499 |
| `mintAsNewHolder` | 45,348 | 225,008 | 107,940 | 736,987 | 5,467 |

### Test contracts

A test contract's public functions are its tests. `.gas-snapshot` lists the gas of each of the 146 tests, one per line; the fuzz tests carry their run count, mean and median, and the invariant carries its run and call counts. Appendix A reproduces it.

## 6. What stands out

**1. A real first mint costs more than the 3-sibling test proof suggests, but only slightly.**

| First mint of a seat | Execution | Transaction |
| --- | ---: | ---: |
| 3-sibling proof (8-seat test tree) | 232,476 | 257,044 |
| 10-sibling proof (48 of 2,000 seats) | 233,344 | 261,484 |
| 11-sibling proof (1,952 of 2,000 seats) | 233,468 | 262,072 |

Each sibling adds about 124 gas of execution and about 634 gas in total once its 32 bytes of calldata are paid for. The full-tree test builds the 2,000-leaf tree in the OpenZeppelin layout with leaves in seat order; the published tree sorts leaves by hash, which changes which seats get 10 siblings but not the lengths.

**2. The first mint of a seat costs 62,106 more execution gas than a later one.** 232,476 against 170,370. By the gas schedule, 44,200 of that is the two hash slots the brief requires to be stored, 17,100 is the keeper list length going from zero rather than from non-zero, and the remaining 806 is proof checking. None of it is avoidable without changing the brief.

**3. The same mint varies by up to 88,300 gas with state the minter does not control.**

| First mint of a seat, 3-sibling proof | Execution | Against the baseline |
| --- | ---: | ---: |
| Baseline: seat 1998, minter's first print, collection already has sales | 232,476 | |
| Seat 0 | 212,576 | −19,900 |
| Minter already holds a print of another seat | 215,376 | −17,100 |
| First mint of the whole collection | 300,876 | +68,400 |

Seat 0 is cheaper because `_seatByToken[tokenId] = 0` writes a zero over a zero. The collection's first mint pays 17,100 extra for each of the two counters and, with this mock token, 17,100 extra for each of the two empty IMD destinations. A wallet estimating gas for one seat should not reuse the number for another.

**4. 26,280 gas of every mint belongs to the mock token, not to the collection.** With a token whose `transferFrom` costs nothing, the first mint executes in 206,196 and the later mint in 144,090; the difference from the baseline is 26,280 in both cases. Replace that share with the real IMD's cost for two `transferFrom` calls from one payer to get mainnet figures. This report does not measure the real IMD: the brief rules out forks.

**5. A mint that fails for lack of allowance burns 89% of a successful mint.** 208,570 execution gas (233,114 per transaction) against 232,476. The brief puts the payment last, after every state write, so this revert is the most expensive one by a wide margin; the next is `InvalidArtProof` at 12,011. A mint page that checks allowance and balance before sending avoids it.

**6. `keepersOf` is the only function whose cost grows with input.** 5,464 gas for one keeper and 118,529 for fifty, which is 2,307 gas per keeper. It is a view that the contract never calls itself, and each keeper costs a seat transfer and a paid mint to add, so growth is slow and self-funded. A contract that calls it on-chain pays that slope. `keeperCount` is 3,001 at both lengths, `tokenURI` is 64,232 for keeper 50 against 65,223 for keeper 1, and the fifty-first mint of a seat executes in 150,470, which is exactly the second mint (170,370) less the 19,900 seat-0 saving. Minting does not get dearer as a seat's history grows.

**7. `burn` earns more refund than it can use.** It clears three slots, worth 4,800 each (14,400) by the gas schedule, but the refund is capped at a fifth of the transaction: 9,310. The owner pays 37,242 per burn.

**8. Three storage choices cost gas on every mint.** These are observations for a future revision, not defects; the first is measured, the other two follow from the gas schedule.

- `_seatByToken` takes a new slot per print: 19,900 gas, measured as the seat-0 difference. Solady's ERC721 keeps 96 spare bits beside the owner in the slot `_mint` already writes (`_mintAndSetExtraDataUnchecked`), enough for a seat id below 2,000. That is 8.6% of a first mint and 11.7% of a later one.
- `_lastTokenId` and `totalSupply` are two slots, each rewritten on every mint at 5,000 gas. Sharing one slot would save about 4,900.
- `price` is a third slot read cold on every mint for 2,100 gas; it could share the same slot.
- The acknowledgement hash is recomputed on each call rather than stored as a constant (the hash does not appear in the runtime bytecode). The cost is under 284 gas, the gap between the `SeatOutOfRange` and `InvalidAcknowledgement` reverts.

**9. Cheap reverts are priced by calldata, not by execution.** `transferFrom` executes 464 gas before reverting but costs 23,350 per transaction, and a mint with a wrong acknowledgement executes 961 but costs 29,920, because the EIP-7623 floor applies.

**10. Owner actions are cheap.** `lowerPrice` costs 30,019 per transaction (25,147 when lowering to zero, which earns a refund), `transferOwnership` 29,177 and `renounceOwnership` 23,520.

## 7. Reproducing

```sh
export FOUNDRY_FUZZ_SEED=0x258a7c604e4ecf43d19d496a3e7246017ed6d715704735aece7ae6334e9f2cb7
forge build --sizes                          # the six non-test contracts
forge test                                   # 146 tests
forge test --match-path 'test/gas/*' -vv     # prints one GAS|contract|function|scenario|execution|refund|transaction row per test
forge snapshot --check                       # compares against .gas-snapshot
forge test --gas-report                      # the suite-wide tables in sections 4 and 5
```

`forge build --sizes` does not list test or script contracts. Their sizes come from the `deployedBytecode` of each file under `out/`.

## Appendix A. `.gas-snapshot`

| Test | Gas |
| --- | --- |
| `DeploySeatPortraitsGasTest:testGas_run()` | gas: 2000485 |
| `DeploySeatPortraitsTest:testConstructorRejectsEveryZeroAddress()` | gas: 325458 |
| `DeploySeatPortraitsTest:testConstructorRejectsPayingTheCollectionItself()` | gas: 181497 |
| `DeploySeatPortraitsTest:testConstructorRejectsZeroRootAndEmptyArtBaseAndZeroPrice()` | gas: 252782 |
| `DeploySeatPortraitsTest:testDeployScriptRejectsZeroOwner()` | gas: 63311 |
| `DeploySeatPortraitsTest:testDeployScriptUsesArgumentsAndExplicitOwner()` | gas: 1819121 |
| `DeploymentSizeTest:testSize_SeatPortraits_fitsDeploymentLimits()` | gas: 1914711 |
| `DeploymentSizeTest:testSize_supportContracts_fitDeploymentLimits()` | gas: 283093 |
| `MockContractsGasTest:testGas_MockIMD_allowance()` | gas: 21705 |
| `MockContractsGasTest:testGas_MockIMD_approve()` | gas: 100861 |
| `MockContractsGasTest:testGas_MockIMD_balanceOf()` | gas: 19179 |
| `MockContractsGasTest:testGas_MockIMD_decimals()` | gas: 14443 |
| `MockContractsGasTest:testGas_MockIMD_mint()` | gas: 80708 |
| `MockContractsGasTest:testGas_MockIMD_transfer()` | gas: 105653 |
| `MockContractsGasTest:testGas_MockIMD_transferFrom()` | gas: 139315 |
| `MockContractsGasTest:testGas_MockIdentity_approve()` | gas: 108297 |
| `MockContractsGasTest:testGas_MockIdentity_balanceOf()` | gas: 18857 |
| `MockContractsGasTest:testGas_MockIdentity_getApproved()` | gas: 19065 |
| `MockContractsGasTest:testGas_MockIdentity_isApprovedForAll()` | gas: 21551 |
| `MockContractsGasTest:testGas_MockIdentity_mint()` | gas: 107115 |
| `MockContractsGasTest:testGas_MockIdentity_name()` | gas: 16092 |
| `MockContractsGasTest:testGas_MockIdentity_ownerOf()` | gas: 19093 |
| `MockContractsGasTest:testGas_MockIdentity_safeTransferFrom()` | gas: 132220 |
| `MockContractsGasTest:testGas_MockIdentity_safeTransferFromWithData()` | gas: 156329 |
| `MockContractsGasTest:testGas_MockIdentity_setApprovalForAll()` | gas: 103354 |
| `MockContractsGasTest:testGas_MockIdentity_supportsInterface()` | gas: 14877 |
| `MockContractsGasTest:testGas_MockIdentity_symbol()` | gas: 16202 |
| `MockContractsGasTest:testGas_MockIdentity_tokenURI()` | gas: 18021 |
| `MockContractsGasTest:testGas_MockIdentity_transferFrom()` | gas: 129574 |
| `SeatPortraitsAdminGasTest:testGas_burn()` | gas: 115720 |
| `SeatPortraitsAdminGasTest:testGas_burn_revertsForMissingToken()` | gas: 67149 |
| `SeatPortraitsAdminGasTest:testGas_burn_revertsForNonOwner()` | gas: 70211 |
| `SeatPortraitsAdminGasTest:testGas_cancelOwnershipHandover_alwaysReverts()` | gas: 45663 |
| `SeatPortraitsAdminGasTest:testGas_completeOwnershipHandover_alwaysReverts()` | gas: 66436 |
| `SeatPortraitsAdminGasTest:testGas_lowerPrice()` | gas: 69767 |
| `SeatPortraitsAdminGasTest:testGas_lowerPrice_revertsForNonOwner()` | gas: 68033 |
| `SeatPortraitsAdminGasTest:testGas_lowerPrice_revertsWhenNotLower()` | gas: 67617 |
| `SeatPortraitsAdminGasTest:testGas_lowerPrice_toZero()` | gas: 65052 |
| `SeatPortraitsAdminGasTest:testGas_renounceOwnership()` | gas: 51672 |
| `SeatPortraitsAdminGasTest:testGas_renounceOwnership_revertsForNonOwner()` | gas: 56559 |
| `SeatPortraitsAdminGasTest:testGas_requestOwnershipHandover_alwaysReverts()` | gas: 45663 |
| `SeatPortraitsAdminGasTest:testGas_transferOwnership()` | gas: 74011 |
| `SeatPortraitsAdminGasTest:testGas_transferOwnership_revertsForNonOwner()` | gas: 69246 |
| `SeatPortraitsFirstEverMintGasTest:testGas_mint_firstMintOfCollection()` | gas: 538931 |
| `SeatPortraitsFreeTokenMintGasTest:testGas_mint_alreadyProvenSeat_freeToken()` | gas: 271922 |
| `SeatPortraitsFreeTokenMintGasTest:testGas_mint_firstMintOfSeat_freeToken()` | gas: 420177 |
| `SeatPortraitsFullTreeGasTest:testGas_mint_firstMintOfSeat_elevenSiblingProof()` | gas: 557923 |
| `SeatPortraitsFullTreeGasTest:testGas_mint_firstMintOfSeat_tenSiblingProof()` | gas: 543007 |
| `SeatPortraitsGasTest:testGasAlreadyProvenMint()` | gas: 217348 |
| `SeatPortraitsGasTest:testGasFirstMint()` | gas: 319437 |
| `SeatPortraitsGasTest:testGasTokenURI()` | gas: 73150 |
| `SeatPortraitsInvariantTest:invariant_NoIMDOrETHHeldAndSupplyMatchesHistory()` | runs: 256, calls: 16384, reverts: 0 |
| `SeatPortraitsKeeperHistoryGasTest:testGas_keeperCount_fiftyKeepers()` | gas: 17113 |
| `SeatPortraitsKeeperHistoryGasTest:testGas_keepersOf_fiftyKeepers()` | gas: 142406 |
| `SeatPortraitsKeeperHistoryGasTest:testGas_mint_fiftyFirstKeeper()` | gas: 298981 |
| `SeatPortraitsKeeperHistoryGasTest:testGas_tokenURI_fiftiethKeeper()` | gas: 92794 |
| `SeatPortraitsMintGasTest:testGas_mint_alreadyProvenSeat()` | gas: 343019 |
| `SeatPortraitsMintGasTest:testGas_mint_firstMintOfSeat()` | gas: 483393 |
| `SeatPortraitsMintGasTest:testGas_mint_firstMintOfSeatByWalletHoldingAPrint()` | gas: 445300 |
| `SeatPortraitsMintGasTest:testGas_mint_firstMintOfSeatZero()` | gas: 440331 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsAlreadyMinted()` | gas: 165889 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsInvalidAcknowledgement()` | gas: 242070 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsInvalidArtProof()` | gas: 253386 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsNotSeatHolder()` | gas: 250403 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsNotSeatHolderForUnmintedSeat()` | gas: 250783 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsOnMissingAllowance()` | gas: 473786 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsSeatOutOfRange()` | gas: 163342 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsUnexpectedArtProof()` | gas: 252351 |
| `SeatPortraitsSoulboundGasTest:testGas_approve_alwaysReverts()` | gas: 103430 |
| `SeatPortraitsSoulboundGasTest:testGas_safeTransferFromWithData_alwaysReverts()` | gas: 128020 |
| `SeatPortraitsSoulboundGasTest:testGas_safeTransferFrom_alwaysReverts()` | gas: 104114 |
| `SeatPortraitsSoulboundGasTest:testGas_setApprovalForAll_alwaysReverts()` | gas: 107228 |
| `SeatPortraitsSoulboundGasTest:testGas_transferFrom_alwaysReverts()` | gas: 103762 |
| `SeatPortraitsTest:testAllTransferAndApprovalPathsRevert()` | gas: 517911 |
| `SeatPortraitsTest:testAlreadyProvenSeatRejectsEitherHashOrAnyProof()` | gas: 589235 |
| `SeatPortraitsTest:testApprovedIdentityOperatorCannotMint()` | gas: 276413 |
| `SeatPortraitsTest:testBurnPreservesHistoryAndOnlyPrintOwnerCanBurn()` | gas: 986010 |
| `SeatPortraitsTest:testContractSeatHolderCanMintWithoutReceiverHook()` | gas: 760527 |
| `SeatPortraitsTest:testEtherCannotBeSentWithMintOrOwnershipCalls()` | gas: 267726 |
| `SeatPortraitsTest:testFalseERC20ReturnRollsBackBothPaymentsAndMint()` | gas: 469894 |
| `SeatPortraitsTest:testFuzzMintSplit(uint256,uint256,address)` | runs: 256, μ: 1459396, ~: 1461673 |
| `SeatPortraitsTest:testFuzzOutOfRangeSeatReverts(uint256)` | runs: 256, μ: 92089, ~: 92002 |
| `SeatPortraitsTest:testHolderCanMintAndBothEventsAndPaymentsAreExact()` | gas: 544560 |
| `SeatPortraitsTest:testInterfaceSupport()` | gas: 34210 |
| `SeatPortraitsTest:testInvalidArtProofsLeaveSeatUnproven()` | gas: 416656 |
| `SeatPortraitsTest:testKeptReportsBurnedShareNotPayeeShareAtOddPrices()` | gas: 698594 |
| `SeatPortraitsTest:testLaterMintWithShortAllowancePreservesFirstPrintAndCanBeRetried()` | gas: 1067518 |
| `SeatPortraitsTest:testMalformedIdentityOwnerResponseCannotAuthorizeMint()` | gas: 257486 |
| `SeatPortraitsTest:testNewSeatHolderMintsKeeperTwoAtSamePrice()` | gas: 884397 |
| `SeatPortraitsTest:testNonHolderCannotMintEvenWithValidProof()` | gas: 170910 |
| `SeatPortraitsTest:testOddPriceGivesExtraWeiToPayee()` | gas: 480100 |
| `SeatPortraitsTest:testOneWalletCanMintDifferentSeats()` | gas: 693153 |
| `SeatPortraitsTest:testOneWeiPriceSendsBothPaymentsDirectlyFromMinter()` | gas: 470014 |
| `SeatPortraitsTest:testOwnerCanOnlyLowerPriceAndMayLowerToZero()` | gas: 540217 |
| `SeatPortraitsTest:testOwnershipTransferAndRenounce()` | gas: 278616 |
| `SeatPortraitsTest:testReentrantFirstMintFromPaymentHookCannotMintSameSeatTwice()` | gas: 1585588 |
| `SeatPortraitsTest:testReentrantLaterMintFromPaymentHookCannotMintSameSeatTwice()` | gas: 1723558 |
| `SeatPortraitsTest:testSameWalletCannotMintTwice()` | gas: 429521 |
| `SeatPortraitsTest:testShortAllowanceRollsBackBothPaymentsAndMint()` | gas: 902230 |
| `SeatPortraitsTest:testShortBalanceRollsBackBothPaymentsAndMint()` | gas: 507944 |
| `SeatPortraitsTest:testSoladyHandoverEntryPointsAreDisabled()` | gas: 84728 |
| `SeatPortraitsTest:testTokenURIContainsExactJSONAndHashes()` | gas: 1041018 |
| `SeatPortraitsTest:testTokenViewsRejectUnmintedToken()` | gas: 57897 |
| `SeatPortraitsTest:testUnmintedIdentitySeatRevertsEvenWithValidProof()` | gas: 172386 |
| `SeatPortraitsTest:testWrongAcknowledgementReverts()` | gas: 162502 |
| `SeatPortraitsViewGasTest:testGas_DISCLAIMER()` | gas: 17619 |
| `SeatPortraitsViewGasTest:testGas_artBase()` | gas: 23205 |
| `SeatPortraitsViewGasTest:testGas_artRoot()` | gas: 17607 |
| `SeatPortraitsViewGasTest:testGas_balanceOf()` | gas: 19946 |
| `SeatPortraitsViewGasTest:testGas_burnSink()` | gas: 17915 |
| `SeatPortraitsViewGasTest:testGas_externalBase()` | gas: 21404 |
| `SeatPortraitsViewGasTest:testGas_getApproved()` | gas: 19421 |
| `SeatPortraitsViewGasTest:testGas_hasMinted()` | gas: 19287 |
| `SeatPortraitsViewGasTest:testGas_hashesOf()` | gas: 24301 |
| `SeatPortraitsViewGasTest:testGas_identity()` | gas: 17652 |
| `SeatPortraitsViewGasTest:testGas_imd()` | gas: 18394 |
| `SeatPortraitsViewGasTest:testGas_isApprovedForAll()` | gas: 22483 |
| `SeatPortraitsViewGasTest:testGas_isProven()` | gas: 17413 |
| `SeatPortraitsViewGasTest:testGas_keeperCount()` | gas: 17941 |
| `SeatPortraitsViewGasTest:testGas_keeperIndexOf()` | gas: 22582 |
| `SeatPortraitsViewGasTest:testGas_keepersOf()` | gas: 23593 |
| `SeatPortraitsViewGasTest:testGas_locked()` | gas: 17746 |
| `SeatPortraitsViewGasTest:testGas_name()` | gas: 19095 |
| `SeatPortraitsViewGasTest:testGas_owner()` | gas: 18019 |
| `SeatPortraitsViewGasTest:testGas_ownerOf()` | gas: 19670 |
| `SeatPortraitsViewGasTest:testGas_ownershipHandoverExpiresAt()` | gas: 20305 |
| `SeatPortraitsViewGasTest:testGas_payee()` | gas: 18399 |
| `SeatPortraitsViewGasTest:testGas_price()` | gas: 17359 |
| `SeatPortraitsViewGasTest:testGas_seatOf()` | gas: 20059 |
| `SeatPortraitsViewGasTest:testGas_supportsInterface()` | gas: 15363 |
| `SeatPortraitsViewGasTest:testGas_symbol()` | gas: 19469 |
| `SeatPortraitsViewGasTest:testGas_tokenURI()` | gas: 364180 |
| `SeatPortraitsViewGasTest:testGas_totalSupply()` | gas: 17029 |
| `SeatPortraitsWalletGasTest:testAlreadyProvenMintDoesSameWorkAtWalletGas()` | gas: 4115608 |
| `SeatPortraitsWalletGasTest:testFirstMintDoesSameWorkAtWalletGas()` | gas: 3121977 |
| `TestHelperContractsGasTest:testGas_ContractKeeper_mintPortrait()` | gas: 508180 |
| `TestHelperContractsGasTest:testGas_HookIMD_allowance()` | gas: 21027 |
| `TestHelperContractsGasTest:testGas_HookIMD_approve()` | gas: 97050 |
| `TestHelperContractsGasTest:testGas_HookIMD_balanceOf()` | gas: 19036 |
| `TestHelperContractsGasTest:testGas_HookIMD_mint()` | gas: 76757 |
| `TestHelperContractsGasTest:testGas_HookIMD_transferFrom()` | gas: 137712 |
| `TestHelperContractsGasTest:testGas_ReentrantKeeper_alreadyMintedReverts()` | gas: 16653 |
| `TestHelperContractsGasTest:testGas_ReentrantKeeper_attempts()` | gas: 16768 |
| `TestHelperContractsGasTest:testGas_ReentrantKeeper_mintPortrait()` | gas: 861983 |
| `TestHelperContractsGasTest:testGas_ReentrantKeeper_onPay()` | gas: 91049 |
| `TestHelperContractsGasTest:testGas_ReentrantKeeper_successes()` | gas: 16538 |
