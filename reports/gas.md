# SeatPortraits: gas and size report

This report measures the accepted implementation as it stands after the delegate.xyz minting feature (`mintAsDelegate`) was added. No contract, script or configuration file was changed. This job added five files under `test/gas/` (187 measured calls in total across `test/gas/`), rewrote `.gas-snapshot`, and rewrote this file. Section 2 holds the block the brief asks to be added to the README; the README itself is outside the paths this job may change.

| Headline | Result |
| --- | ---: |
| `SeatPortraits` runtime bytecode | 8,472 bytes (16,104 under the 24,576 limit; 7,087 before this feature) |
| Direct first mint of a seat (`mint`, 11-sibling proof as on a 2,000-seat tree) | 262,227 gas per transaction |
| Delegated first mint, delegate holds `delegateAll` | 271,123 gas per transaction |
| Delegated first mint, delegate holds `delegateContract` | 273,488 gas per transaction |
| Delegated first mint, delegate holds `delegateERC721` | 275,841 gas per transaction |
| Direct mint of an already-proven seat | 192,762 gas per transaction |
| Delegated mint of an already-proven seat, `delegateAll` / `delegateContract` / `delegateERC721` | 201,658 / 204,023 / 206,376 gas per transaction |
| `tokenURI` call | 65,267 gas (the same for a print a delegate minted) |
| Contracts over 24,576 bytes | 5 (all are test contracts, see Defects) |
| Foundry | forge 1.8.3 (commit cae51ad), solc 0.8.26 |

A delegated mint costs the delegate 8,896 to 13,614 gas more than the same mint sent by the seat holder. Before it, the vault sends one registry transaction of 157,922 to 181,585 gas (section 6). The mint figures include what the mock IMD token charges for two `transferFrom` calls and what the vendored registry charges for one read; section 7 separates both.

## 1. Defects

### D1. 5 contracts exceed the 24,576-byte deployed-size limit

| Contract | Source | Runtime bytes | Over the limit by |
| --- | --- | ---: | ---: |
| `SeatPortraitsDelegateTest` | `test/SeatPortraitsDelegate.t.sol` | 103,395 | 78,819 |
| `SeatPortraitsTest` | `test/SeatPortraits.t.sol` | 63,193 | 38,617 |
| `SeatPortraitsDelegateInvariantTest` | `test/SeatPortraitsDelegateInvariant.t.sol` | 39,131 | 14,555 |
| `SeatPortraitsDelegateFundingTest` | `test/SeatPortraitsDelegateInvariant.t.sol` | 34,432 | 9,856 |
| `SeatPortraitsInvariantTest` | `test/SeatPortraitsInvariant.t.sol` | 25,056 | 480 |

All of them are Foundry test contracts written by earlier contributors; three of the five arrived with the delegate tests. The EVM would refuse to deploy any of them (EIP-170). They run only because `forge test` lifts the limit for test contracts.

- **Effect on the product:** none. None is ever deployed, and `SeatPortraits` itself is 16,104 bytes inside the limit.
- **Effect on the project:** `forge build --sizes` leaves test contracts out of its table and exits 0, so nothing flags them. The suite cannot run on a tool or chain that enforces the limit.
- **Not fixed here:** bringing them under the limit means splitting accepted test files, which the brief says stay unchanged. It is recorded in `.imd-findings.json`.
- **Fix:** split each test contract by topic until every part is under 24,576 bytes. The fixture alone (collection, mocks, forge-std) is about 20,000 bytes, so a part holds only a handful of tests.

Every test contract added by this job is under the limit; the largest is `SeatPortraitsDelegateProvenSeatGasTest` at 24,115 bytes. They stay small by reading the registry's runtime code from the build (`vm.getDeployedCode`) instead of embedding its creation code.

### D2. The README's measurement table predates the delegate feature

The brief asks for the README to carry gas for both mint paths, the runtime size and the Foundry version. The README's table still holds the figures from before `mintAsDelegate` was added, and has no delegated figure at all.

| README line | README says | Same test today (`SeatPortraitsGasTest`) |
| --- | ---: | ---: |
| First mint of a seat | 262,775 gas | 262,930 gas |
| Mint of an already-proven seat | 198,137 gas | 198,277 gas |
| `tokenURI` | 70,978 gas | 71,022 gas |
| `SeatPortraits` runtime bytecode | 7,087 bytes | 8,472 bytes |
| Delegated first mint, per scope | absent | section 2 |
| Delegated mint of an already-proven seat | absent | section 2 |

The README also says its mint figures exclude transaction intrinsic gas. They reproduce only with forge's `isolate` mode on (the effective setting on the measuring machine; `foundry.toml` does not set it), and in that mode they include the 21,000 base cost and the calldata cost. The contract is not affected; the documented numbers are. The README is outside the paths this job may change, so the replacement block is in section 2 and the gap is recorded in `.imd-findings.json`.

## 2. Block for the README

Ready to replace the table under "Local checks and measurements". Every figure is taken from the tables in sections 5 and 6.

```markdown
| Measurement | Result |
| --- | ---: |
| Direct first mint of a seat (`mint`) | 262,227 gas |
| Delegated first mint of a seat (`mintAsDelegate`), delegate holds `delegateAll` | 271,123 gas |
| Delegated first mint of a seat (`mintAsDelegate`), delegate holds `delegateContract` | 273,488 gas |
| Delegated first mint of a seat (`mintAsDelegate`), delegate holds `delegateERC721` | 275,841 gas |
| Direct mint of an already-proven seat (`mint`) | 192,762 gas |
| Delegated mint of an already-proven seat (`mintAsDelegate`), delegate holds `delegateAll` | 201,658 gas |
| Delegated mint of an already-proven seat (`mintAsDelegate`), delegate holds `delegateContract` | 204,023 gas |
| Delegated mint of an already-proven seat (`mintAsDelegate`), delegate holds `delegateERC721` | 206,376 gas |
| `tokenURI` | 65,267 gas |
| `SeatPortraits` runtime bytecode | 8,472 bytes (limit 24,576) |

Measured with Foundry 1.8.3 (forge commit cae51ad), solc 0.8.26, via-IR, 200 optimizer runs, Cancun. Mint figures are what the sender's wallet pays for the whole transaction: 21,000 base, calldata and execution. First mints carry an 11-sibling proof, as 1,952 of the 2,000 seats do on the full tree; the other 48 carry 10 and cost 588 less. All mints are the keeper's first print, for a four-digit seat, at the 2 IMD price, with balances already at both destinations. They use the test IMD token and a local build of the delegate.xyz v2 registry; the live IMD token and registry will charge somewhat differently. A delegated mint also needs one earlier transaction from the vault to the registry: 157,922 gas for `delegateAll`, 159,141 for `delegateContract`, 181,585 for `delegateERC721`. `tokenURI` is the cost of the call itself. Full tables: [reports/gas.md](reports/gas.md).
```

## 3. Method

- Foundry 1.8.3 (forge commit `cae51ad458f6abb64852b7709eb784352429825d`), solc 0.8.26, via-IR, optimizer 200 runs, EVM target cancun, as pinned in `foundry.toml`.
- Fuzz seed `0x089a49144e798bcff86af2b020ea5b2b19587138301adb5dfffd32237da0aa2d` for the whole suite and for `.gas-snapshot`.
- Each row in sections 5 and 6 comes from one test in `test/gas/` that makes the measured call first, from a cold start, and asserts the result afterwards. Tests are named for the function they measure, for example `testGas_mintAsDelegate_firstMintOfSeat_delegateERC721`.
- **Execution** is the gas used inside the called contract, before refunds. It leaves out the 21,000 base cost and the calldata cost.
- **Refund** is what the call earns back for clearing storage, capped at a fifth of the transaction (EIP-3529).
- **Transaction** is 21,000 + calldata + execution − refund, and never less than the EIP-7623 calldata floor. It is what a wallet pays for sending the call directly. Views have no transaction figure.
- The rows were produced with `isolate` on and again with `FOUNDRY_ISOLATE=false`; all 187 are identical in both modes. `.gas-snapshot` holds whole-test totals, which do depend on the mode; it was written with the machine default (`isolate` on) and `forge snapshot --check` passes against it.
- The delegate registry is the delegate.xyz v2 source vendored under `test/delegate-registry/`, compiled with this project's settings and placed at `DELEGATE_REGISTRY` (`0x00000000000000447e69651d841bD8D104Bed493`) with `vm.etch`. Its account and storage are cold when the measured call starts, as on mainnet. The registry deployed on mainnet was compiled by its authors with their own settings, so its cost for the same read differs by a small amount this report does not measure: the brief rules out running against any chain.
- The suite is 304 tests in 35 suites, all passing in both modes: 146 at the parent commit, 71 from the delegate tests, and 87 added by this job. No existing test file was changed.
- Nothing was deployed, broadcast or run against any chain.

## 4. Contract sizes

Sizes are read from the build artifacts under `out/` after a clean build. `forge build --sizes` prints the same numbers for the contracts it lists (it leaves out tests and scripts). Limits: 24,576 bytes of runtime code (EIP-170) and 49,152 bytes of initcode (EIP-3860).

### Project contracts

| Contract | Source | Role | Runtime bytes | Initcode bytes | Runtime margin | Status |
| --- | --- | --- | ---: | ---: | ---: | --- |
| `SeatPortraits` | `src/SeatPortraits.sol` | deployable | 8,472 | 10,550 | 16,104 | ok |
| `DeploySeatPortraits` | `script/DeploySeatPortraits.s.sol` | deploy script (runs in forge, not deployed) | 11,430 | 11,473 | 13,146 | ok |
| `DelegateRegistry` | `test/delegate-registry/DelegateRegistry.sol` | vendored delegate.xyz registry (test dependency) | 6,406 | 6,432 | 18,170 | ok |
| `MockIdentity` | `test/mocks/SeatPortraitMocks.sol` | test mock or helper | 2,149 | 2,175 | 22,427 | ok |
| `ReentrantKeeper` | `test/SeatPortraits.t.sol` | test mock or helper | 1,430 | 1,725 | 23,146 | ok |
| `ReentrantRegistry` | `test/SeatPortraitsDelegate.t.sol` | test mock or helper | 1,328 | 1,354 | 23,248 | ok |
| `MockIMD` | `test/mocks/SeatPortraitMocks.sol` | test mock or helper | 994 | 1,020 | 23,582 | ok |
| `ContractKeeper` | `test/SeatPortraits.t.sol` | test mock or helper | 827 | 853 | 23,749 | ok |
| `HookIMD` | `test/SeatPortraits.t.sol` | test mock or helper | 792 | 818 | 23,784 | ok |
| `BadIdentity` | `test/SeatPortraitsDelegate.t.sol` | test mock or helper | 352 | 378 | 24,224 | ok |
| `WritingRegistry` | `test/SeatPortraitsDelegate.t.sol` | test mock or helper | 272 | 298 | 24,304 | ok |
| `RevertingRegistry` | `test/SeatPortraitsDelegate.t.sol` | test mock or helper | 106 | 130 | 24,470 | ok |
| `ShortReturnRegistry` | `test/SeatPortraitsDelegate.t.sol` | test mock or helper | 71 | 95 | 24,505 | ok |
| `ValueRegistry` | `test/SeatPortraitsDelegate.t.sol` | test mock or helper | 70 | 94 | 24,506 | ok |
| `EmptyReturnRegistry` | `test/SeatPortraitsDelegate.t.sol` | test mock or helper | 63 | 87 | 24,513 | ok |
| `DelegateMintHandler` | `test/SeatPortraitsDelegateInvariant.t.sol` | invariant handler | 12,353 | 13,262 | 12,223 | ok |
| `SeatPortraitsHandler` | `test/SeatPortraitsInvariant.t.sol` | invariant handler | 11,507 | 11,976 | 13,069 | ok |
| `SeatPortraitsDelegateTest` | `test/SeatPortraitsDelegate.t.sol` | test contract | 103,395 | 103,449 | −78,819 | **over the limit (D1)** |
| `SeatPortraitsTest` | `test/SeatPortraits.t.sol` | test contract | 63,193 | 63,245 | −38,617 | **over the limit (D1)** |
| `SeatPortraitsDelegateInvariantTest` | `test/SeatPortraitsDelegateInvariant.t.sol` | test contract | 39,131 | 39,183 | −14,555 | **over the limit (D1)** |
| `SeatPortraitsDelegateFundingTest` | `test/SeatPortraitsDelegateInvariant.t.sol` | test contract | 34,432 | 34,484 | −9,856 | **over the limit (D1)** |
| `SeatPortraitsInvariantTest` | `test/SeatPortraitsInvariant.t.sol` | test contract | 25,056 | 25,108 | −480 | **over the limit (D1)** |
| `SeatPortraitsDelegateProvenSeatGasTest` | `test/gas/SeatPortraitsDelegateMintGas.t.sol` | test contract | 24,115 | 24,167 | 461 | ok |
| `SeatPortraitsDelegateVaultRevertGasTest` | `test/gas/SeatPortraitsDelegateRevertGas.t.sol` | test contract | 24,087 | 24,139 | 489 | ok |
| `SeatPortraitsDelegateFullTreeGasTest` | `test/gas/SeatPortraitsDelegateMintGas.t.sol` | test contract | 23,952 | 24,004 | 624 | ok |
| `DeploySeatPortraitsTest` | `test/DeploySeatPortraits.t.sol` | test contract | 23,881 | 23,933 | 695 | ok |
| `SeatPortraitsDelegateFirstMintGasTest` | `test/gas/SeatPortraitsDelegateMintGas.t.sol` | test contract | 23,809 | 23,861 | 767 | ok |
| `SeatPortraitsDelegatePayerRevertGasTest` | `test/gas/SeatPortraitsDelegateRevertGas.t.sol` | test contract | 23,735 | 23,787 | 841 | ok |
| `TestHelperContractsGasTest` | `test/gas/SupportContractsGas.t.sol` | test contract | 23,713 | 23,765 | 863 | ok |
| `SeatPortraitsDelegateBusyRegistryGasTest` | `test/gas/SeatPortraitsDelegateMintGas.t.sol` | test contract | 23,261 | 23,313 | 1,315 | ok |
| `SeatPortraitsAdminGasTest` | `test/gas/SeatPortraitsAdminGas.t.sol` | test contract | 23,039 | 23,091 | 1,537 | ok |
| `SeatPortraitsDelegateArtRevertGasTest` | `test/gas/SeatPortraitsDelegateRevertGas.t.sol` | test contract | 22,900 | 22,952 | 1,676 | ok |
| `SeatPortraitsDelegateInputRevertGasTest` | `test/gas/SeatPortraitsDelegateRevertGas.t.sol` | test contract | 22,894 | 22,946 | 1,682 | ok |
| `SeatPortraitsDelegateViewGasTest` | `test/gas/SeatPortraitsDelegateMintGas.t.sol` | test contract | 22,732 | 22,784 | 1,844 | ok |
| `SeatPortraitsDelegateNoRegistryGasTest` | `test/gas/SeatPortraitsDelegateRevertGas.t.sol` | test contract | 22,684 | 22,736 | 1,892 | ok |
| `SeatPortraitsViewGasTest` | `test/gas/SeatPortraitsViewGas.t.sol` | test contract | 22,510 | 22,562 | 2,066 | ok |
| `SeatPortraitsDelegateNotDelegateGasTest` | `test/gas/SeatPortraitsDelegateRevertGas.t.sol` | test contract | 22,024 | 22,076 | 2,552 | ok |
| `SeatPortraitsMintRevertGasTest` | `test/gas/SeatPortraitsMintGas.t.sol` | test contract | 21,711 | 21,763 | 2,865 | ok |
| `SeatPortraitsWalletGasTest` | `test/SeatPortraitsWalletGas.t.sol` | test contract | 20,963 | 21,015 | 3,613 | ok |
| `DeploySeatPortraitsGasTest` | `test/gas/SupportContractsGas.t.sol` | test contract | 19,341 | 19,393 | 5,235 | ok |
| `MockContractsGasTest` | `test/gas/SupportContractsGas.t.sol` | test contract | 19,276 | 19,328 | 5,300 | ok |
| `DelegateRegistryGasTest` | `test/gas/DelegateRegistryGas.t.sol` | test contract | 19,147 | 19,199 | 5,429 | ok |
| `SeatPortraitsMintGasTest` | `test/gas/SeatPortraitsMintGas.t.sol` | test contract | 18,771 | 18,823 | 5,805 | ok |
| `SeatPortraitsSoulboundGasTest` | `test/gas/SeatPortraitsAdminGas.t.sol` | test contract | 18,362 | 18,414 | 6,214 | ok |
| `SeatPortraitsFullTreeGasTest` | `test/gas/SeatPortraitsScalingGas.t.sol` | test contract | 17,974 | 18,026 | 6,602 | ok |
| `SeatPortraitsKeeperHistoryGasTest` | `test/gas/SeatPortraitsScalingGas.t.sol` | test contract | 17,882 | 17,934 | 6,694 | ok |
| `DelegateStandInsGasTest` | `test/gas/DelegateRegistryGas.t.sol` | test contract | 17,635 | 17,687 | 6,941 | ok |
| `SeatPortraitsFreeTokenMintGasTest` | `test/gas/SeatPortraitsScalingGas.t.sol` | test contract | 17,379 | 17,431 | 7,197 | ok |
| `DeploymentSizeTest` | `test/gas/SupportContractsGas.t.sol` | test contract | 14,606 | 14,658 | 9,970 | ok |
| `SeatPortraitsFirstEverMintGasTest` | `test/gas/SeatPortraitsScalingGas.t.sol` | test contract | 14,336 | 14,388 | 10,240 | ok |
| `SeatPortraitsGasTest` | `test/SeatPortraitsGas.t.sol` | test contract | 13,958 | 14,010 | 10,618 | ok |
| `DelegateMintHandlerGasTest` | `test/gas/DelegateMintHandlerGas.t.sol` | test contract | 11,728 | 11,780 | 12,848 | ok |

`SeatPortraits` grew from 7,087 to 8,472 runtime bytes with the delegate feature (+1,385). Its initcode is 10,550 bytes without constructor arguments and 11,158 bytes with the working configuration, 37,994 under the initcode limit. `DeploymentSizeTest` asserts both limits on the deployed instance, so a later change that breaks either one fails `forge test`; `testSize_delegateSupportContracts_fitDeploymentLimits` does the same for the registry and the stand-ins.

### Libraries with bytecode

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
| `RegistryHashes` | `test/delegate-registry/libraries/RegistryHashes.sol` | 57 | 85 |
| `RegistryOps` | `test/delegate-registry/libraries/RegistryOps.sol` | 57 | 85 |
| `RegistryStorage` | `test/delegate-registry/libraries/RegistryStorage.sol` | 57 | 85 |

### Contracts with no bytecode

Interfaces and abstract contracts compile to nothing and have a deployed size of 0 bytes: `CommonBase`, `DelegateFixture`, `DelegateGasMeter`, `DelegateHandlerFixture`, `DelegateRevertMeter`, `ERC721`, `FrameGas`, `GasMeter`, `IDelegateRegistry`, `IERC5192`, `IMulticall3`, `IPayHook`, `ISeatIdentity`, `Ownable`, `Script`, `ScriptBase`, `SeatArtFixture`, `SeatPortraitsFixture`, `SeededGasMeter`, `StdAssertions`, `StdChains`, `StdCheats`, `StdCheatsSafe`, `StdInvariant`, `StdUtils`, `Test`, `TestBase`, `Vm`, `VmContractHelper37`, `VmContractHelper39`, `VmContractHelper51`, `VmContractHelper52`, `VmContractHelper53`, `VmSafe`, `WalletGas`.

## 5. `SeatPortraits`: gas per public function

The ABI has 43 functions: the 41 of the parent commit plus `mintAsDelegate` and `DELEGATE_REGISTRY`. Every one has at least one row below; the script that builds this report fails if one is missing.

### Functions that change state

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `mint` | first mint of the collection (seat 1999, 3-sibling proof, empty IMD destinations) | 301,031 | 0 | 325,599 |
| `mint` | first mint of a seat (seat 7, 11-sibling proof from a 2,000-seat tree, minter's first print) | 233,623 | 0 | 262,227 |
| `mint` | first mint of a seat (seat 1998, 10-sibling proof from a 2,000-seat tree, minter's first print) | 233,499 | 0 | 261,639 |
| `mint` | first mint of a seat (seat 1998, 3-sibling proof, minter's first print) | 232,631 | 0 | 257,199 |
| `mint` | first mint of a seat with no code at the registry address (seat 1998, 3-sibling proof, minter's first print) | 232,631 | 0 | 257,199 |
| `mint` | first mint of a seat with the registry deployed and the minter's wallet delegated (seat 1998, 3-sibling proof, minter's first print) | 232,631 | 0 | 257,199 |
| `mint` | first mint of a seat (seat 1997, 3-sibling proof, minter already holds a print) | 215,531 | 0 | 240,087 |
| `mint` | first mint of seat 0 (3-sibling proof, minter's first print) | 212,731 | 0 | 237,275 |
| `mint` | first mint of a seat (seat 1998, 3-sibling proof) with a token whose transferFrom costs nothing | 206,351 | 0 | 230,919 |
| `mint` | mint of an already-proven seat (seat 1999, keeper 2, minter's first print) | 170,510 | 0 | 192,762 |
| `mint` | mint of an already-proven seat with the registry deployed and the minter's wallet delegated (seat 1999, keeper 2, minter's first print) | 170,510 | 0 | 192,762 |
| `mint` | mint of an already-proven seat (seat 0, keeper 51, minter's first print) | 150,610 | 0 | 172,838 |
| `mint` | mint of an already-proven seat (seat 1999, keeper 2) with a token whose transferFrom costs nothing | 144,230 | 0 | 166,482 |
| `mintAsDelegate` | first mint of a seat, delegate holds delegateERC721 (seat 7, 11-sibling proof from a 2,000-seat tree, vault's first print) | 246,869 | 0 | 275,841 |
| `mintAsDelegate` | first mint of a seat, delegate holds delegateERC721 (seat 1998, 3-sibling proof, vault's first print) | 245,877 | 0 | 270,813 |
| `mintAsDelegate` | first mint of a seat, delegate holds delegateERC721, vault has 57 live delegations out and the delegate 52 in (seat 1998, 3-sibling proof) | 245,877 | 0 | 270,813 |
| `mintAsDelegate` | first mint of a seat, delegate holds delegateContract (seat 7, 11-sibling proof from a 2,000-seat tree, vault's first print) | 244,516 | 0 | 273,488 |
| `mintAsDelegate` | first mint of a seat, delegate holds delegateContract (seat 1998, 3-sibling proof, vault's first print) | 243,524 | 0 | 268,460 |
| `mintAsDelegate` | first mint of a seat, delegate holds delegateAll (seat 7, 11-sibling proof from a 2,000-seat tree, vault's first print) | 242,151 | 0 | 271,123 |
| `mintAsDelegate` | first mint of a seat, caller is the vault and has delegated its wallet to itself (seat 1998, 3-sibling proof) | 241,159 | 0 | 266,095 |
| `mintAsDelegate` | first mint of a seat, delegate holds delegateAll (seat 1998, 3-sibling proof, vault's first print) | 241,159 | 0 | 266,095 |
| `mintAsDelegate` | first mint of seat 0, delegate holds delegateAll (3-sibling proof, vault's first print) | 221,259 | 0 | 246,171 |
| `mintAsDelegate` | mint of an already-proven seat, delegate holds delegateERC721 (seat 1999, keeper 2, vault's first print) | 183,756 | 0 | 206,376 |
| `mintAsDelegate` | mint of an already-proven seat, delegate holds delegateContract (seat 1999, keeper 2, vault's first print) | 181,403 | 0 | 204,023 |
| `mintAsDelegate` | mint of an already-proven seat, delegate holds delegateAll (seat 1999, keeper 2, vault's first print) | 179,038 | 0 | 201,658 |
| `burn` | owner burns their only print (supply 2 to 1) | 25,370 | 9,314 | 37,260 |
| `burn` | vault burns a print that a delegate minted (supply 3 to 2) | 25,370 | 9,314 | 37,260 |
| `lowerPrice` | owner lowers 2e18 to 0 (clears the slot) | 8,755 | 4,800 | 25,147 |
| `lowerPrice` | owner lowers 2e18 to 1e18 | 8,755 | 0 | 30,019 |
| `transferOwnership` | owner hands over to another address | 7,789 | 0 | 29,221 |
| `renounceOwnership` | owner renounces (clears the slot) | 7,278 | 4,800 | 23,542 |

The constructor is not callable after deployment; section 6 gives the creation cost.

### Calls that revert

What a failed transaction costs the sender. The eight entry points marked "always reverts" can never succeed: five ERC-721 transfer and approval functions and three ownership-handover functions.

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `mint` | reverts TransferFromFailed (first mint, no IMD allowance) | 208,725 | 0 | 233,269 |
| `mint` | reverts InvalidArtProof (wrong jpg hash, 3-sibling proof) | 12,160 | 0 | 36,728 |
| `mint` | reverts UnexpectedArtProof (hashes and proof on a proven seat) | 11,298 | 0 | 35,866 |
| `mint` | reverts NotSeatHolder (valid proof, another wallet's seat) | 9,051 | 0 | 33,619 |
| `mint` | reverts NotSeatHolder (identity.ownerOf reverts for the seat) | 8,911 | 0 | 33,443 |
| `mint` | reverts AlreadyMinted (keeper 1 of seat 1999 again) | 3,302 | 0 | 25,554 |
| `mint` | reverts InvalidAcknowledgement | 1,029 | 0 | 29,920 |
| `mint` | reverts SeatOutOfRange (seat 2000) | 745 | 0 | 24,130 |
| `mintAsDelegate` | reverts TransferFromFailed (delegateAll, first mint, delegate has no IMD allowance, vault has one) | 217,253 | 0 | 242,189 |
| `mintAsDelegate` | reverts NotDelegate (caller has no delegation from the vault) | 20,141 | 0 | 45,077 |
| `mintAsDelegate` | reverts NotDelegate (caller holds delegateAll for the right "mint" only) | 20,141 | 0 | 45,077 |
| `mintAsDelegate` | reverts NotDelegate (caller holds delegateERC721 for other seats of the vault) | 20,141 | 0 | 45,053 |
| `mintAsDelegate` | reverts NotDelegate (caller is the seat holder, with no delegation to itself) | 20,141 | 0 | 45,053 |
| `mintAsDelegate` | reverts NotDelegate (delegateAll was revoked) | 20,141 | 0 | 45,077 |
| `mintAsDelegate` | reverts InvalidArtProof (delegateAll, wrong jpg hash, 3-sibling proof) | 18,533 | 0 | 43,469 |
| `mintAsDelegate` | reverts UnexpectedArtProof (delegateAll, hashes and proof on a proven seat) | 17,670 | 0 | 42,606 |
| `mintAsDelegate` | reverts NotDelegate (no code at the registry address) | 11,998 | 0 | 36,934 |
| `mintAsDelegate` | reverts NotSeatHolder (valid proof and a live delegation, but the named vault does not hold the seat) | 8,955 | 0 | 33,891 |
| `mintAsDelegate` | reverts NotSeatHolder (identity.ownerOf reverts for the seat) | 8,777 | 0 | 33,677 |
| `mintAsDelegate` | reverts AlreadyMinted (vault is keeper 1 of seat 1999, minted directly) | 3,162 | 0 | 25,782 |
| `mintAsDelegate` | reverts InvalidAcknowledgement | 888 | 0 | 30,840 |
| `mintAsDelegate` | reverts SeatOutOfRange (seat 2000) | 604 | 0 | 25,050 |
| `burn` | reverts NotTokenOwner | 2,786 | 0 | 23,990 |
| `burn` | reverts NotTokenOwner (the delegate that minted the print) | 2,786 | 0 | 23,990 |
| `burn` | reverts TokenDoesNotExist | 2,730 | 0 | 23,934 |
| `lowerPrice` | reverts PriceMustDecrease (same price) | 4,559 | 0 | 25,823 |
| `lowerPrice` | reverts Unauthorized (not the owner) | 2,414 | 0 | 23,678 |
| `transferOwnership` | reverts Unauthorized (not the owner) | 3,229 | 0 | 24,661 |
| `renounceOwnership` | reverts Unauthorized (not the owner) | 2,759 | 0 | 23,823 |
| `approve` | always reverts Soulbound | 311 | 0 | 22,430 |
| `cancelOwnershipHandover` | always reverts OwnershipHandoverDisabled | 533 | 0 | 21,597 |
| `completeOwnershipHandover` | always reverts OwnershipHandoverDisabled | 1,037 | 0 | 22,469 |
| `requestOwnershipHandover` | always reverts OwnershipHandoverDisabled | 379 | 0 | 21,443 |
| `safeTransferFrom(address,address,uint256)` | always reverts Soulbound | 596 | 0 | 23,350 |
| `safeTransferFrom(address,address,uint256,bytes)` | always reverts Soulbound | 1,080 | 0 | 24,020 |
| `setApprovalForAll` | always reverts Soulbound | 863 | 0 | 22,435 |
| `transferFrom` | always reverts Soulbound | 486 | 0 | 23,350 |

### Views

Nobody pays for these in a transaction of their own. The figure is what an `eth_call` spends, or what another contract would pay on top of the 2,600 cold account access.

| Function | Scenario | Gas |
| --- | --- | ---: |
| `artBase` | 49-byte string, 3 slots | 7,147 |
| `artRoot` | immutable | 431 |
| `balanceOf` | wallet with 1 print | 2,868 |
| `burnSink` | immutable | 474 |
| `DELEGATE_REGISTRY` | constant | 651 |
| `DISCLAIMER` | 93-byte constant | 1,360 |
| `externalBase` | 32-byte string, 2 slots | 5,392 |
| `getApproved` | live print | 4,572 |
| `hashesOf` | proven seat, 2 slots | 5,254 |
| `hasMinted` | vault whose print a delegate minted | 2,521 |
| `hasMinted` | wallet that minted | 2,521 |
| `identity` | immutable | 430 |
| `imd` | immutable | 914 |
| `isApprovedForAll` | never approved | 3,258 |
| `isProven` | proven seat | 2,523 |
| `keeperCount` | seat with 1 keeper | 3,045 |
| `keeperCount` | seat with 50 keepers | 3,045 |
| `keeperIndexOf` | live print | 7,708 |
| `keepersOf` | seat with 1 keeper | 5,508 |
| `keepersOf` | seat with 50 keepers | 118,573 |
| `locked` | live print | 3,011 |
| `name` | 12-byte string | 2,832 |
| `owner` | 1 slot | 2,803 |
| `ownerOf` | live print | 2,832 |
| `ownershipHandoverExpiresAt` | never requested | 3,296 |
| `payee` | immutable | 804 |
| `price` | 1 slot | 2,842 |
| `seatOf` | live print | 5,285 |
| `supportsInterface` | ERC-5192 id | 269 |
| `symbol` | 6-byte string | 3,316 |
| `tokenURI` | seat 0, keeper 50 of 50 | 64,276 |
| `tokenURI` | seat 1999, keeper 1, 49-byte artBase | 65,267 |
| `tokenURI` | seat 1999, keeper 2, print minted by a delegate | 65,267 |
| `totalSupply` | 1 slot | 2,424 |

### `forge test --gas-report` across the whole suite

For comparison: every call the 304 tests make to `SeatPortraits`, including the fuzz and invariant runs. With `isolate` on, each non-view figure here includes the 21,000 base cost and calldata, and the minimum is usually a reverting call. The suite's wallet-gas searches call `mint` and `mintAsDelegate` with gas limits too low to start, which is where a minimum near zero comes from.

| Function | Min | Avg | Median | Max | Calls |
| --- | ---: | ---: | ---: | ---: | ---: |
| `DELEGATE_REGISTRY` | 651 | 651 | 651 | 651 | 119 |
| `DISCLAIMER` | 1,360 | 1,360 | 1,360 | 1,360 | 4 |
| `approve` | 21,883 | 21,883 | 21,883 | 21,883 | 3 |
| `artBase` | 2,766 | 4,956 | 4,956 | 7,147 | 2 |
| `artRoot` | 431 | 431 | 431 | 431 | 3 |
| `balanceOf` | 2,868 | 2,868 | 2,868 | 2,868 | 319 |
| `burn` | 23,934 | 35,703 | 43,774 | 46,574 | 4,312 |
| `burnSink` | 474 | 474 | 474 | 474 | 2 |
| `cancelOwnershipHandover` | 21,597 | 21,597 | 21,597 | 21,597 | 2 |
| `completeOwnershipHandover` | 22,469 | 22,469 | 22,469 | 22,469 | 2 |
| `externalBase` | 5,392 | 5,392 | 5,392 | 5,392 | 2 |
| `getApproved` | 4,572 | 4,572 | 4,572 | 4,572 | 4 |
| `hasMinted` | 2,521 | 2,521 | 2,521 | 2,521 | 877 |
| `hashesOf` | 5,254 | 5,254 | 5,254 | 5,254 | 27 |
| `identity` | 430 | 430 | 430 | 430 | 3 |
| `imd` | 914 | 914 | 914 | 914 | 2 |
| `isApprovedForAll` | 3,258 | 3,258 | 3,258 | 3,258 | 4 |
| `isProven` | 2,523 | 2,523 | 2,523 | 2,523 | 93 |
| `keeperCount` | 1,045 | 2,987 | 3,045 | 3,045 | 70 |
| `keeperIndexOf` | 3,280 | 7,358 | 7,708 | 7,708 | 38 |
| `keepersOf` | 3,201 | 8,647 | 5,508 | 118,573 | 34 |
| `locked` | 3,007 | 3,010 | 3,011 | 3,011 | 12 |
| `lowerPrice` | 23,606 | 29,959 | 29,959 | 30,043 | 3,768 |
| `mint` | 0 | 110,611 | 25,554 | 325,599 | 9,568 |
| `mintAsDelegate` | 0 | 383,444 | 31,575 | 1,040,258,040 | 6,992 |
| `name` | 2,832 | 2,832 | 2,832 | 2,832 | 2 |
| `owner` | 2,803 | 2,803 | 2,803 | 2,803 | 11 |
| `ownerOf` | 832 | 2,823 | 2,832 | 2,832 | 6,586 |
| `ownershipHandoverExpiresAt` | 3,296 | 3,296 | 3,296 | 3,296 | 1 |
| `payee` | 804 | 804 | 804 | 804 | 2 |
| `price` | 2,842 | 2,842 | 2,842 | 2,842 | 13 |
| `renounceOwnership` | 21,689 | 25,203 | 23,823 | 28,342 | 5 |
| `requestOwnershipHandover` | 21,443 | 21,443 | 21,443 | 21,443 | 2 |
| `safeTransferFrom(address,address,uint256)` | 22,536 | 22,536 | 22,536 | 22,536 | 3 |
| `safeTransferFrom(address,address,uint256,bytes)` | 23,288 | 23,342 | 23,288 | 23,452 | 3 |
| `seatOf` | 3,120 | 5,262 | 5,285 | 5,285 | 283 |
| `setApprovalForAll` | 863 | 8,053 | 863 | 22,435 | 3 |
| `supportsInterface` | 269 | 310 | 331 | 331 | 6 |
| `symbol` | 3,316 | 3,316 | 3,316 | 3,316 | 2 |
| `tokenURI` | 3,082 | 47,925 | 64,197 | 65,267 | 11 |
| `totalSupply` | 2,424 | 2,424 | 2,424 | 2,424 | 65 |
| `transferFrom` | 22,426 | 22,426 | 22,426 | 22,426 | 3 |
| `transferOwnership` | 22,527 | 26,281 | 24,661 | 29,221 | 7 |

## 6. Other contracts: gas per public function

### `DelegateRegistry` (vendored delegate.xyz v2 registry)

The registry is not part of this project's deliverable and is already live on mainnet; `SeatPortraits` only reads it. It is measured because a delegated mint cannot happen without one registry transaction from the vault, and because its read is part of every delegated mint. The three functions a vault would use for this collection are `delegateAll`, `delegateContract` and `delegateERC721`; `SeatPortraits` calls only `checkDelegateForERC721`.

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `delegateAll` | vault's first delegation, to a wallet that has none | 136,222 | 0 | 157,922 |
| `delegateAll` | vault's sixth delegation, to a wallet that has none | 119,122 | 0 | 140,822 |
| `delegateAll` | vault revokes | 7,876 | 0 | 29,564 |
| `delegateContract` | vault's first delegation, to a wallet that has none | 137,073 | 0 | 159,141 |
| `delegateContract` | vault revokes | 8,637 | 0 | 30,693 |
| `delegateERC1155` | vault's first delegation, amount 5 (not used by SeatPortraits) | 181,416 | 0 | 203,624 |
| `delegateERC20` | vault's first delegation, amount 5 (not used by SeatPortraits) | 158,762 | 0 | 180,818 |
| `delegateERC721` | vault's first delegation, to a wallet that has none | 159,377 | 0 | 181,585 |
| `delegateERC721` | vault revokes | 8,829 | 0 | 31,013 |
| `multicall` | vault's first two delegations in one call (two seats by delegateERC721) | 277,860 | 0 | 302,416 |
| `sweep` | registry holds no ETH | 2,860 | 0 | 23,924 |
| `checkDelegateForAll` | empty rights, found | 3,143 | – | – |
| `checkDelegateForContract` | empty rights, found at the contract scope | 5,401 | – | – |
| `checkDelegateForERC1155` | empty rights, amount 5 found | 7,861 | – | – |
| `checkDelegateForERC20` | empty rights, amount 5 found | 7,860 | – | – |
| `checkDelegateForERC721` | empty rights, found at the token scope (3 slots read) | 7,890 | – | – |
| `checkDelegateForERC721` | empty rights, not found (3 slots read) | 7,890 | – | – |
| `checkDelegateForERC721` | empty rights, found at the contract scope (2 slots read) | 5,537 | – | – |
| `checkDelegateForERC721` | empty rights, found at the wallet scope (1 slot read) | 3,172 | – | – |
| `getDelegationsFromHashes` | 5 live hashes | 61,496 | – | – |
| `getIncomingDelegationHashes` | wallet with 2 incoming delegations | 13,283 | – | – |
| `getIncomingDelegations` | wallet with 2 incoming delegations | 32,587 | – | – |
| `getOutgoingDelegationHashes` | vault with 5 outgoing delegations | 28,228 | – | – |
| `getOutgoingDelegations` | vault with 5 outgoing delegations | 76,467 | – | – |
| `readSlot` | first slot of a live delegation | 2,675 | – | – |
| `readSlots` | first slots of 2 live delegations | 5,759 | – | – |
| `supportsInterface` | IDelegateRegistry id | 292 | – | – |

A first delegation is dear because it fills new storage: the vault's and the delegate's hash lists and the delegation record. `delegateERC721` writes one more slot (the token id) than `delegateAll`, which is the 23,155 gas between them. A vault that has delegated before pays 17,100 less.

### `DeploySeatPortraits` (deploy script)

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `run` | deploys SeatPortraits with the working configuration | 1,941,135 | 0 | 1,967,863 |

`run` is executed by forge on the operator's machine, so nobody pays this figure as such. It bounds the creation transaction: the script's frame holds the CREATE, the constructor and the code deposit.

| Creation of `SeatPortraits`, working configuration | Gas |
| --- | ---: |
| Base cost of a transaction | 21,000 |
| Calldata for 11,158 bytes of initcode and arguments | 168,100 |
| Script frame: CREATE, constructor, code deposit | 1,941,135 |
| **Creation transaction, upper estimate** | **2,130,235** |

Of the script frame, 1,694,400 gas is the code deposit (8,472 bytes at 200 gas each), which is 87% of it. The delegate feature added 277,000 gas of code deposit to the one-time deployment. The script's only other public function is the `IS_SCRIPT` constant inherited from forge-std. Nothing was deployed or broadcast to any chain.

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
| `mintPortrait` | approves, then first mint of the collection (seat 0) | 307,814 | 19,900 | 312,554 |

### `ReentrantKeeper` (test seat holder that re-enters)

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `mintPortrait` | first mint of the collection (seat 1999) with two refused re-entries | 641,601 | 39,800 | 626,837 |
| `onPay` | called directly with no stored mint call | 50,123 | 14,237 | 56,950 |
| `alreadyMintedReverts` | 1 slot | 2,326 | – | – |
| `attempts` | 1 slot | 2,270 | – | – |
| `successes` | 1 slot | 2,304 | – | – |

### `WritingRegistry` (registry stand-in that writes storage before answering)

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `checkDelegateForERC721` | first call (writes its counter, then true) | 22,532 | 0 | 44,968 |
| `calls` | 1 slot | 2,247 | – | – |

### `ReentrantRegistry` (registry stand-in that calls back into the collection)

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `arm` | stores a target and a 4-byte payload | 44,804 | 0 | 66,692 |
| `checkDelegateForERC721` | not armed: calls address zero, which succeeds, so answers false | 5,090 | 0 | 27,526 |
| `lastReentryOk` | 1 slot | 2,282 | – | – |
| `payload` | empty bytes | 2,746 | – | – |
| `target` | 1 slot | 2,356 | – | – |

### `BadIdentity` (identity stand-in whose `ownerOf` misbehaves)

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `set` | changes mode and holder | 10,233 | 0 | 31,805 |
| `holder` | 1 slot | 2,347 | – | – |
| `mode` | 1 slot | 2,241 | – | – |
| `ownerOf` | mode 2: holder with a dirty upper bit | 4,487 | – | – |

### `RevertingRegistry` (registry stand-in, fallback only)

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `fallback` | asked checkDelegateForERC721, reverts | 123 | 0 | 24,590 |

### `EmptyReturnRegistry` (registry stand-in, fallback only)

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `fallback` | asked checkDelegateForERC721, returns 0 bytes | 15 | 0 | 24,590 |

### `ShortReturnRegistry` (registry stand-in, fallback only)

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `fallback` | asked checkDelegateForERC721, returns 31 bytes | 31 | 0 | 24,590 |

### `ValueRegistry` (registry stand-in, fallback only)

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `fallback` | asked checkDelegateForERC721, returns the word 2 | 31 | 0 | 24,590 |

The four fallback-only stand-ins execute 15 to 123 gas; the transaction figure is the EIP-7623 calldata floor for the 164-byte query.

### `SeatPortraitsHandler` (invariant handler of the original suite)

The handler is driven by the invariant run, so its figures are the `forge test --gas-report` spread over that run rather than single calls. Its other public functions are inherited from forge-std.

| Function | Min | Avg | Median | Max | Calls |
| --- | ---: | ---: | ---: | ---: | ---: |
| `assertHistory` | 239,798 | 239,798 | 239,798 | 239,798 | 1 |
| `assertPayments` | 71,117 | 71,117 | 71,117 | 71,117 | 1 |
| `burnAsPrintOwner` | 2,434 | 26,726 | 2,434 | 77,072 | 5,427 |
| `lowerPrice` | 2,314 | 14,184 | 2,314 | 38,642 | 5,384 |
| `mintAsNewHolder` | 45,382 | 222,641 | 108,011 | 737,142 | 5,638 |

### `DelegateMintHandler` (invariant handler of the delegate suite)

The handler is driven by the invariant run, so its figures are the `forge test --gas-report` spread over that run rather than single calls. Its other public functions are inherited from forge-std.

| Function | Min | Avg | Median | Max | Calls |
| --- | ---: | ---: | ---: | ---: | ---: |
| `burn` | 2,957 | 48,050 | 48,805 | 75,969 | 2,809 |
| `burnedSum` | 2,760 | 2,760 | 2,760 | 2,760 | 1 |
| `delegatedMints` | 2,958 | 2,958 | 2,958 | 2,958 | 2 |
| `directMints` | 2,383 | 2,383 | 2,383 | 2,383 | 1 |
| `history` | 2,870 | 2,870 | 2,870 | 2,870 | 4 |
| `identity` | 279 | 279 | 279 | 279 | 1 |
| `imd` | 854 | 854 | 854 | 854 | 1 |
| `liveCount` | 3,041 | 3,041 | 3,041 | 3,041 | 2 |
| `lowerPrice` | 2,298 | 29,666 | 46,552 | 47,062 | 2,801 |
| `mintCount` | 2,738 | 2,738 | 2,738 | 2,738 | 1 |
| `mintDelegated` | 137,231 | 469,690 | 516,809 | 900,727 | 2,759 |
| `mintDirect` | 50,303 | 265,694 | 310,880 | 643,748 | 2,605 |
| `minted` | 2,790 | 2,790 | 2,790 | 2,790 | 20 |
| `owner` | 612 | 612 | 612 | 612 | 1 |
| `paidSum` | 3,002 | 3,002 | 3,002 | 3,002 | 1 |
| `portraits` | 766 | 766 | 766 | 766 | 11 |
| `price` | 2,782 | 2,782 | 2,782 | 2,782 | 1 |
| `registry` | 568 | 568 | 568 | 568 | 1 |
| `seatAt` | 2,509 | 2,509 | 2,509 | 2,509 | 1 |
| `seats` | 2,443 | 2,443 | 2,443 | 2,443 | 1 |
| `spent` | 2,384 | 2,384 | 2,384 | 2,384 | 6 |
| `strayDelegated` | 54,373 | 70,485 | 66,540 | 118,245 | 2,802 |
| `transferSeat` | 17,250 | 62,427 | 65,552 | 82,652 | 2,703 |
| `walletAt` | 2,552 | 2,552 | 2,552 | 2,552 | 1 |
| `wallets` | 2,688 | 2,688 | 2,688 | 2,688 | 1 |

The invariant run reads only some of its getters, so each of the rest has a single measured call:

| Function | Scenario | Execution | Refund | Transaction |
| --- | --- | ---: | ---: | ---: |
| `identity` | immutable | 279 | – | – |
| `imd` | immutable | 854 | – | – |
| `owner` | immutable | 612 | – | – |
| `portraits` | immutable | 766 | – | – |
| `price` | 1 slot | 2,782 | – | – |
| `registry` | immutable | 568 | – | – |
| `seatAt` | second of 4 seats | 2,509 | – | – |
| `seats` | second of 4 seats | 2,443 | – | – |
| `walletAt` | second of 5 wallets | 2,552 | – | – |
| `wallets` | second of 5 wallets | 2,688 | – | – |

### Test contracts

A test contract's public functions are its tests. `.gas-snapshot` lists the gas of each one, one per line; the fuzz tests carry their run count, mean and median, and the invariants carry their run and call counts. It has 306 lines for 304 counted tests because forge's summary counts the three invariants of `SeatPortraitsDelegateInvariantTest` as one test and the snapshot lists each. Appendix A reproduces it.

## 7. What stands out

**1. A delegated mint costs 8,500 to 13,300 more execution gas than a direct one, and the scope of the delegation decides where in that range.**

| First mint of a seat, 3-sibling proof | Execution | Over direct | Transaction | Over direct | Registry read alone |
| --- | ---: | ---: | ---: | ---: | ---: |
| Direct `mint`, seat holder pays | 232,631 |  | 257,199 |  | – |
| `mintAsDelegate`, delegate holds `delegateAll` | 241,159 | +8,528 | 266,095 | +8,896 | 3,172 |
| `mintAsDelegate`, delegate holds `delegateContract` | 243,524 | +10,893 | 268,460 | +11,261 | 5,537 |
| `mintAsDelegate`, delegate holds `delegateERC721` | 245,877 | +13,246 | 270,813 | +13,614 | 7,890 |

The registry looks for the delegation at the wallet scope first, then the contract, then the token, and stops at the first hit; each further scope is one more cold storage read. So `delegateAll` is the cheapest to mint with and `delegateERC721` the dearest, by 4,718 gas. Of the 8,528 for `delegateAll`: 2,600 is the cold access to the registry account, 3,172 is the registry's own work, 2,131 is the `MintedByDelegate` event by the gas schedule (four topics and one word of data), and the remaining 625 is building the query and checking the answer. The transaction figure adds 368 for the extra `vault` argument and the different selector. The overhead is the same on an already-proven seat (+8,528, +10,893, +13,246) and with the 11-sibling proof (+8,528, +10,893, +13,246).

**2. The larger cost of a delegated mint is the vault's delegation, not the mint.**

| What the vault sends once | Transaction | Later revoke |
| --- | ---: | ---: |
| `delegateAll` | 157,922 | 29,564 |
| `delegateContract` | 159,141 | 30,693 |
| `delegateERC721` | 181,585 | 31,013 |

A vault that delegates only to mint one print pays 181,585 gas for the narrowest scope, on top of the delegate's 275,841: 457,426 gas across the two wallets, against 262,227 for a direct mint. The narrow scope is 23,663 dearer to set up and 4,718 dearer to mint with than `delegateAll`; that is the price of not handing the hot wallet the whole vault. A vault that has already delegated for other reasons pays nothing extra. These are figures for the locally built registry (section 3).

**3. The direct path is 155 gas dearer than before the feature, and is otherwise untouched.** A first mint executes in 232,631 against 232,476 at the parent commit, an already-proven mint in 170,510 against 170,370, and `tokenURI` in 65,267 against 65,223. The difference is selector dispatch in a contract with two more functions and the shared routine's extra flag. `mint` costs exactly the same with the registry deployed and the minter's wallet delegated (232,631), and with no code at the registry address at all (232,631): it never calls the registry.

**4. No special case for the seat holder.** A seat holder who calls `mintAsDelegate` for its own seat after delegating its wallet to itself pays 241,159, the same as any `delegateAll` delegate and 8,528 more than calling `mint`. Without a delegation to itself the call reverts `NotDelegate`. A mint page should send seat holders to `mint`.

**5. What a failed delegated mint costs.**

| `mintAsDelegate` reverts | Execution | Transaction | Same revert on `mint` |
| --- | ---: | ---: | ---: |
| `NotSeatHolder` (named vault does not hold the seat) | 8,955 | 33,891 | 9,051 |
| `NotDelegate` (registry deployed, no matching delegation) | 20,141 | 45,077 | – |
| `NotDelegate` (no code at the registry address) | 11,998 | 36,934 | – |
| `InvalidArtProof` (after the registry said yes, `delegateAll`) | 18,533 | 43,469 | 12,160 |
| `TransferFromFailed` (delegate has no IMD allowance) | 217,253 | 242,189 | 208,725 |

Every `NotDelegate` from a deployed registry costs the same 20,141, whether the caller has no delegation, a revoked one, one for another seat or one limited to a named right: the registry reads all three scopes and finds none. The dear failure is the payment: the brief puts the two IMD transfers last, so a delegate without allowance burns 90% of a successful mint (217,253 of 241,159). The vault's allowance does not rescue it; the test leaves the vault's 10 IMD allowance in place and the call still reverts. A mint page that checks the delegate's allowance and balance, `isProven`, and `checkDelegateForERC721` before sending avoids all of these.

**6. A delegated mint does not get dearer as the registry fills.** With 57 live delegations out of the vault and 52 into the delegate, the `delegateERC721` mint executes in 245,877, identical to the 245,877 measured with a handful. The registry finds a delegation by hashing its terms, not by walking a list. Its enumeration views do grow (`getOutgoingDelegations` is 76,467 gas for five), but `SeatPortraits` never calls them.

**7. A real first mint costs more than the 3-sibling test proof suggests, but only slightly.**

| First mint of a seat | Direct, transaction | Delegated (`delegateERC721`), transaction |
| --- | ---: | ---: |
| 3-sibling proof (8-seat test tree) | 257,199 | 270,813 |
| 10-sibling proof (48 of 2,000 seats) | 261,639 | – |
| 11-sibling proof (1,952 of 2,000 seats) | 262,227 | 275,841 |

Each sibling adds about 124 gas of execution and about 628 gas in total once its 32 bytes of calldata are paid for, on either path. The full-tree tests build the 2,000-leaf tree in the OpenZeppelin layout with leaves in seat order; the published tree sorts leaves by hash, which changes which seats get 10 siblings but not the lengths.

**8. The first mint of a seat costs 62,121 more execution gas than a later one, on both paths.** 232,631 against 170,510 direct, 241,159 against 179,038 delegated. By the gas schedule, 44,200 of that is the two hash slots the brief requires to be stored, 17,100 is the keeper list length going from zero rather than from non-zero, and the rest is proof checking. None of it is avoidable without changing the brief.

**9. The same mint varies by up to 88,300 gas with state the minter does not control.**

| First mint of a seat, 3-sibling proof | Execution | Against the baseline |
| --- | ---: | ---: |
| Baseline: direct, seat 1998, minter's first print, collection already has sales | 232,631 |  |
| Seat 0 | 212,731 | −19,900 |
| Minter already holds a print of another seat | 215,531 | −17,100 |
| First mint of the whole collection | 301,031 | +68,400 |
| Delegated (`delegateAll`), seat 1998 | 241,159 | +8,528 |
| Delegated (`delegateAll`), seat 0 | 221,259 | −11,372 |

Seat 0 is cheaper because `_seatByToken[tokenId] = 0` writes a zero over a zero. The collection's first mint pays 17,100 extra for each of the two counters and, with this mock token, 17,100 extra for each of the two empty IMD destinations. On the delegated path the print-count slot that goes from zero is the vault's, so "first print" means the vault's first, whoever pays. A wallet estimating gas for one seat should not reuse the number for another.

**10. 26,280 gas of every mint belongs to the mock token, not to the collection.** With a token whose `transferFrom` costs nothing, the direct first mint executes in 206,351 and the later mint in 144,230; the difference from the baseline is 26,280 in both cases, and the delegated path makes the same two calls. Replace that share with the real IMD's cost for two `transferFrom` calls from one payer to get mainnet figures. This report does not measure the real IMD or the live registry: the brief rules out forks.

**11. `keepersOf` is the only function whose cost grows with input.** 5,508 gas for one keeper and 118,573 for fifty, which is 2,307 gas per keeper. It is a view that the contract never calls itself, and each keeper costs a seat transfer and a paid mint to add, so growth is slow and self-funded. A contract that calls it on-chain pays that slope. `tokenURI` is 64,276 for keeper 50 against 65,267 for keeper 1, and the fifty-first mint of a seat executes in 150,610, which is the second mint (170,510) less the 19,900 seat-0 saving. Minting does not get dearer as a seat's history grows, by either path: both run the same internal routine.

**12. `burn` earns more refund than it can use.** It clears three slots, worth 4,800 each (14,400) by the gas schedule, but the refund is capped at a fifth of the transaction: 9,314. The owner pays 37,260 per burn. Burning a print that a delegate minted costs the vault the same (37,260); the delegate that paid for it cannot burn it and loses 23,990 trying.

**13. Storage choices that cost gas on every mint.** These are observations for a future revision, not defects; the first is measured, the others follow from the gas schedule. They apply to both paths.

- `_seatByToken` takes a new slot per print: 19,900 gas, measured as the seat-0 difference. Solady's ERC721 keeps 96 spare bits beside the owner in the slot `_mint` already writes (`_mintAndSetExtraDataUnchecked`), enough for a seat id below 2,000. That is 8.6% of a direct first mint and 11.7% of a later one.
- `_lastTokenId` and `totalSupply` are two slots, each rewritten on every mint at 5,000 gas. Sharing one slot would save about 4,900.
- `price` is a third slot read cold on every mint for 2,100 gas; it could share the same slot.
- The acknowledgement hash is recomputed on each call rather than stored as a constant. The cost is under 300 gas, the gap between the `SeatOutOfRange` and `InvalidAcknowledgement` reverts.
- On the delegated path, `Kept` already carries the seat, the vault and the token id; `MintedByDelegate` repeats them to add the delegate, for 2,131 gas. The brief asks for both events.

**14. Cheap reverts are priced by calldata, not by execution.** A `mintAsDelegate` for seat 2000 executes 604 gas before reverting but costs 25,050 per transaction, and one with a wrong acknowledgement executes 888 but costs 30,840, because the EIP-7623 floor applies.

**15. Owner actions are cheap and unchanged in kind.** `lowerPrice` costs 30,019 per transaction (25,147 when lowering to zero, which earns a refund), `transferOwnership` 29,221 and `renounceOwnership` 23,542. The feature added no owner function.

**16. Two tests in the snapshot use about a billion gas each, and the reason is worth knowing.** `SeatPortraitsDelegateTest:testRegistryIsStaticcalled` (1,040,471,188) and `testReentrantRegistryChangesNothing` (1,024,868,938) swap the registry for a stand-in that tries to write state. Under `STATICCALL` a write halts the callee and takes all the gas it was given, and `mintAsDelegate` gives the registry everything it has left but a sixty-fourth. That is where the suite-wide maximum of 1,040,258,040 for `mintAsDelegate` comes from: it is the test's whole gas allowance, not a cost of minting. The gate still fails closed (the first test reverts `NotDelegate`, the second mints once and changes nothing else), which is what those tests are for. With the real registry the read costs 3,172 to 7,890 gas, and its code at that address cannot change, so no caller meets this on mainnet. A gas limit on the registry call would bound the loss if the address ever held other code, as on a chain where it is unclaimed; the brief asks for a plain staticcall, so this is an observation and not a defect.

## 8. Reproducing

```sh
export FOUNDRY_FUZZ_SEED=0x089a49144e798bcff86af2b020ea5b2b19587138301adb5dfffd32237da0aa2d
forge build --sizes                          # the non-test contracts
forge test                                   # 304 tests
forge test --match-path 'test/gas/*' -vv     # prints one GAS|contract|function|scenario|execution|refund|transaction row per test
forge snapshot --check                       # compares against .gas-snapshot
forge test --gas-report                      # the suite-wide tables in sections 5 and 6
```

`forge build --sizes` does not list test or script contracts. Their sizes come from the `deployedBytecode` of each file under `out/`. On a machine with little memory the via-IR build of the whole project in one compiler run can be killed; building path by path (`forge build src script`, then each test file) produces the same artifacts.

## Appendix A. `.gas-snapshot`

| Test | Gas |
| --- | --- |
| `DelegateMintHandlerGasTest:testGas_DelegateMintHandler_identity()` | gas: 16791 |
| `DelegateMintHandlerGasTest:testGas_DelegateMintHandler_imd()` | gas: 17542 |
| `DelegateMintHandlerGasTest:testGas_DelegateMintHandler_owner()` | gas: 17190 |
| `DelegateMintHandlerGasTest:testGas_DelegateMintHandler_portraits()` | gas: 17256 |
| `DelegateMintHandlerGasTest:testGas_DelegateMintHandler_price()` | gas: 17310 |
| `DelegateMintHandlerGasTest:testGas_DelegateMintHandler_registry()` | gas: 14816 |
| `DelegateMintHandlerGasTest:testGas_DelegateMintHandler_seatAt()` | gas: 16935 |
| `DelegateMintHandlerGasTest:testGas_DelegateMintHandler_seats()` | gas: 16605 |
| `DelegateMintHandlerGasTest:testGas_DelegateMintHandler_walletAt()` | gas: 19271 |
| `DelegateMintHandlerGasTest:testGas_DelegateMintHandler_wallets()` | gas: 19451 |
| `DelegateRegistryGasTest:testGas_checkDelegateForAll()` | gas: 20389 |
| `DelegateRegistryGasTest:testGas_checkDelegateForContract()` | gas: 24811 |
| `DelegateRegistryGasTest:testGas_checkDelegateForERC1155()` | gas: 26995 |
| `DelegateRegistryGasTest:testGas_checkDelegateForERC20()` | gas: 27306 |
| `DelegateRegistryGasTest:testGas_checkDelegateForERC721_delegateAll()` | gas: 23903 |
| `DelegateRegistryGasTest:testGas_checkDelegateForERC721_delegateContract()` | gas: 25932 |
| `DelegateRegistryGasTest:testGas_checkDelegateForERC721_delegateERC721()` | gas: 28159 |
| `DelegateRegistryGasTest:testGas_checkDelegateForERC721_noDelegation()` | gas: 28277 |
| `DelegateRegistryGasTest:testGas_delegateAll()` | gas: 223484 |
| `DelegateRegistryGasTest:testGas_delegateAll_laterDelegation()` | gas: 206937 |
| `DelegateRegistryGasTest:testGas_delegateAll_revoke()` | gas: 99466 |
| `DelegateRegistryGasTest:testGas_delegateContract()` | gas: 248580 |
| `DelegateRegistryGasTest:testGas_delegateContract_revoke()` | gas: 113222 |
| `DelegateRegistryGasTest:testGas_delegateERC1155()` | gas: 314283 |
| `DelegateRegistryGasTest:testGas_delegateERC20()` | gas: 279260 |
| `DelegateRegistryGasTest:testGas_delegateERC721()` | gas: 289165 |
| `DelegateRegistryGasTest:testGas_delegateERC721_revoke()` | gas: 124501 |
| `DelegateRegistryGasTest:testGas_getDelegationsFromHashes()` | gas: 97120 |
| `DelegateRegistryGasTest:testGas_getIncomingDelegationHashes()` | gas: 28653 |
| `DelegateRegistryGasTest:testGas_getIncomingDelegations()` | gas: 49358 |
| `DelegateRegistryGasTest:testGas_getOutgoingDelegationHashes()` | gas: 44151 |
| `DelegateRegistryGasTest:testGas_getOutgoingDelegations()` | gas: 94438 |
| `DelegateRegistryGasTest:testGas_multicall()` | gas: 586629 |
| `DelegateRegistryGasTest:testGas_readSlot()` | gas: 19438 |
| `DelegateRegistryGasTest:testGas_readSlots()` | gas: 29623 |
| `DelegateRegistryGasTest:testGas_supportsInterface()` | gas: 12904 |
| `DelegateRegistryGasTest:testGas_sweep()` | gas: 45153 |
| `DelegateStandInsGasTest:testGas_BadIdentity_holder()` | gas: 18615 |
| `DelegateStandInsGasTest:testGas_BadIdentity_mode()` | gas: 16365 |
| `DelegateStandInsGasTest:testGas_BadIdentity_ownerOf()` | gas: 21512 |
| `DelegateStandInsGasTest:testGas_BadIdentity_set()` | gas: 93778 |
| `DelegateStandInsGasTest:testGas_EmptyReturnRegistry_fallback()` | gas: 120280 |
| `DelegateStandInsGasTest:testGas_ReentrantRegistry_arm()` | gas: 154516 |
| `DelegateStandInsGasTest:testGas_ReentrantRegistry_checkDelegateForERC721()` | gas: 126140 |
| `DelegateStandInsGasTest:testGas_ReentrantRegistry_lastReentryOk()` | gas: 16687 |
| `DelegateStandInsGasTest:testGas_ReentrantRegistry_payload()` | gas: 17853 |
| `DelegateStandInsGasTest:testGas_ReentrantRegistry_target()` | gas: 17085 |
| `DelegateStandInsGasTest:testGas_RevertingRegistry_fallback()` | gas: 118067 |
| `DelegateStandInsGasTest:testGas_ShortReturnRegistry_fallback()` | gas: 120922 |
| `DelegateStandInsGasTest:testGas_ValueRegistry_fallback()` | gas: 121009 |
| `DelegateStandInsGasTest:testGas_WritingRegistry_calls()` | gas: 16631 |
| `DelegateStandInsGasTest:testGas_WritingRegistry_checkDelegateForERC721()` | gas: 149439 |
| `DelegateStandInsGasTest:testSize_delegateSupportContracts_fitDeploymentLimits()` | gas: 76156 |
| `DeploySeatPortraitsGasTest:testGas_run()` | gas: 2278391 |
| `DeploySeatPortraitsTest:testConstructorRejectsEveryZeroAddress()` | gas: 327094 |
| `DeploySeatPortraitsTest:testConstructorRejectsPayingTheCollectionItself()` | gas: 182315 |
| `DeploySeatPortraitsTest:testConstructorRejectsZeroRootAndEmptyArtBaseAndZeroPrice()` | gas: 254008 |
| `DeploySeatPortraitsTest:testDeployScriptRejectsZeroOwner()` | gas: 63311 |
| `DeploySeatPortraitsTest:testDeployScriptUsesArgumentsAndExplicitOwner()` | gas: 2097268 |
| `DeploymentSizeTest:testSize_SeatPortraits_fitsDeploymentLimits()` | gas: 2187952 |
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
| `SeatPortraitsAdminGasTest:testGas_burn()` | gas: 115848 |
| `SeatPortraitsAdminGasTest:testGas_burn_revertsForMissingToken()` | gas: 67193 |
| `SeatPortraitsAdminGasTest:testGas_burn_revertsForNonOwner()` | gas: 70255 |
| `SeatPortraitsAdminGasTest:testGas_cancelOwnershipHandover_alwaysReverts()` | gas: 45685 |
| `SeatPortraitsAdminGasTest:testGas_completeOwnershipHandover_alwaysReverts()` | gas: 66786 |
| `SeatPortraitsAdminGasTest:testGas_lowerPrice()` | gas: 69811 |
| `SeatPortraitsAdminGasTest:testGas_lowerPrice_revertsForNonOwner()` | gas: 68077 |
| `SeatPortraitsAdminGasTest:testGas_lowerPrice_revertsWhenNotLower()` | gas: 67661 |
| `SeatPortraitsAdminGasTest:testGas_lowerPrice_toZero()` | gas: 65096 |
| `SeatPortraitsAdminGasTest:testGas_renounceOwnership()` | gas: 51738 |
| `SeatPortraitsAdminGasTest:testGas_renounceOwnership_revertsForNonOwner()` | gas: 56625 |
| `SeatPortraitsAdminGasTest:testGas_requestOwnershipHandover_alwaysReverts()` | gas: 45685 |
| `SeatPortraitsAdminGasTest:testGas_transferOwnership()` | gas: 74099 |
| `SeatPortraitsAdminGasTest:testGas_transferOwnership_revertsForNonOwner()` | gas: 69334 |
| `SeatPortraitsDelegateArtRevertGasTest:testGas_mintAsDelegate_revertsInvalidArtProof()` | gas: 320554 |
| `SeatPortraitsDelegateArtRevertGasTest:testGas_mintAsDelegate_revertsUnexpectedArtProof()` | gas: 319511 |
| `SeatPortraitsDelegateBusyRegistryGasTest:testGas_mintAsDelegate_firstMintOfSeat_fiftyOtherDelegations()` | gas: 562788 |
| `SeatPortraitsDelegateFirstMintGasTest:testGas_mintAsDelegate_firstMintOfSeatZero_delegateAll()` | gas: 536984 |
| `SeatPortraitsDelegateFirstMintGasTest:testGas_mintAsDelegate_firstMintOfSeat_callerIsVault()` | gas: 516344 |
| `SeatPortraitsDelegateFirstMintGasTest:testGas_mintAsDelegate_firstMintOfSeat_delegateAll()` | gas: 563962 |
| `SeatPortraitsDelegateFirstMintGasTest:testGas_mintAsDelegate_firstMintOfSeat_delegateContract()` | gas: 566156 |
| `SeatPortraitsDelegateFirstMintGasTest:testGas_mintAsDelegate_firstMintOfSeat_delegateERC721()` | gas: 568553 |
| `SeatPortraitsDelegateFullTreeGasTest:testGas_mintAsDelegate_firstMintOfSeat_elevenSiblingProof_delegateAll()` | gas: 609348 |
| `SeatPortraitsDelegateFullTreeGasTest:testGas_mintAsDelegate_firstMintOfSeat_elevenSiblingProof_delegateContract()` | gas: 611795 |
| `SeatPortraitsDelegateFullTreeGasTest:testGas_mintAsDelegate_firstMintOfSeat_elevenSiblingProof_delegateERC721()` | gas: 614258 |
| `SeatPortraitsDelegateFundingTest:testOneDelegateCanPayForEverySeatWalletPair()` | gas: 7275838 |
| `SeatPortraitsDelegateInputRevertGasTest:testGas_mintAsDelegate_revertsInvalidAcknowledgement()` | gas: 302652 |
| `SeatPortraitsDelegateInputRevertGasTest:testGas_mintAsDelegate_revertsSeatOutOfRange()` | gas: 223538 |
| `SeatPortraitsDelegateInvariantTest:invariant_NoCustody()` | runs: 256, calls: 16384, reverts: 0 |
| `SeatPortraitsDelegateInvariantTest:invariant_OnePrintPerSeatWallet()` | runs: 256, calls: 16384, reverts: 0 |
| `SeatPortraitsDelegateInvariantTest:invariant_PaymentsConserved()` | runs: 256, calls: 16384, reverts: 0 |
| `SeatPortraitsDelegateInvariantTest:testHandlerExercisesBothPaths()` | gas: 3602816 |
| `SeatPortraitsDelegateNoRegistryGasTest:testGas_mintAsDelegate_revertsNotDelegate_noCodeAtRegistry()` | gas: 313942 |
| `SeatPortraitsDelegateNoRegistryGasTest:testGas_mint_firstMintOfSeat_noCodeAtRegistry()` | gas: 452710 |
| `SeatPortraitsDelegateNotDelegateGasTest:testGas_mintAsDelegate_revertsNotDelegate_delegationForAnotherSeat()` | gas: 321723 |
| `SeatPortraitsDelegateNotDelegateGasTest:testGas_mintAsDelegate_revertsNotDelegate_noDelegation()` | gas: 322137 |
| `SeatPortraitsDelegateNotDelegateGasTest:testGas_mintAsDelegate_revertsNotDelegate_revokedDelegation()` | gas: 322034 |
| `SeatPortraitsDelegateNotDelegateGasTest:testGas_mintAsDelegate_revertsNotDelegate_rightsSpecificDelegation()` | gas: 347088 |
| `SeatPortraitsDelegatePayerRevertGasTest:testGas_mintAsDelegate_revertsNotDelegate_callerIsVault()` | gas: 330677 |
| `SeatPortraitsDelegatePayerRevertGasTest:testGas_mintAsDelegate_revertsOnMissingAllowance()` | gas: 529737 |
| `SeatPortraitsDelegateProvenSeatGasTest:testGas_mintAsDelegate_alreadyProvenSeat_delegateAll()` | gas: 428525 |
| `SeatPortraitsDelegateProvenSeatGasTest:testGas_mintAsDelegate_alreadyProvenSeat_delegateContract()` | gas: 431044 |
| `SeatPortraitsDelegateProvenSeatGasTest:testGas_mintAsDelegate_alreadyProvenSeat_delegateERC721()` | gas: 433221 |
| `SeatPortraitsDelegateProvenSeatGasTest:testGas_mint_alreadyProvenSeat_registryPresent()` | gas: 323455 |
| `SeatPortraitsDelegateProvenSeatGasTest:testGas_mint_firstMintOfSeat_registryPresent()` | gas: 461586 |
| `SeatPortraitsDelegateTest:testAllowanceForBurnHalfOnlyReverts()` | gas: 665434 |
| `SeatPortraitsDelegateTest:testAlreadyMintedDelegatedAfterDirect()` | gas: 589614 |
| `SeatPortraitsDelegateTest:testAlreadyMintedDirectAfterDelegated()` | gas: 595814 |
| `SeatPortraitsDelegateTest:testAlreadyMintedPrecedesNotDelegate()` | gas: 730923 |
| `SeatPortraitsDelegateTest:testAlreadyMintedSameDelegateTwice()` | gas: 598148 |
| `SeatPortraitsDelegateTest:testAlreadyMintedSecondDelegate()` | gas: 746315 |
| `SeatPortraitsDelegateTest:testDelegateCannotBurnMoveOrApprove()` | gas: 783172 |
| `SeatPortraitsDelegateTest:testDelegateUsesUpVaultsOnePrint()` | gas: 887180 |
| `SeatPortraitsDelegateTest:testDelegatedFirstMintSameAtWalletGas()` | gas: 3724116 |
| `SeatPortraitsDelegateTest:testDelegatedFirstPrintNeedsProof()` | gas: 507021 |
| `SeatPortraitsDelegateTest:testDelegatedMintDelegateAll()` | gas: 833970 |
| `SeatPortraitsDelegateTest:testDelegatedMintDelegateAllOddPrice()` | gas: 866992 |
| `SeatPortraitsDelegateTest:testDelegatedMintDelegateContract()` | gas: 840496 |
| `SeatPortraitsDelegateTest:testDelegatedMintDelegateContractOddPrice()` | gas: 872942 |
| `SeatPortraitsDelegateTest:testDelegatedMintDelegateERC721()` | gas: 865017 |
| `SeatPortraitsDelegateTest:testDelegatedMintDelegateERC721OddPrice()` | gas: 877421 |
| `SeatPortraitsDelegateTest:testDelegatedMintTokenURINamesKeeperOne()` | gas: 649425 |
| `SeatPortraitsDelegateTest:testDelegatedProvenMintSameAtWalletGas()` | gas: 4055091 |
| `SeatPortraitsDelegateTest:testDelegationCheckedAtMintTimeOnly()` | gas: 703547 |
| `SeatPortraitsDelegateTest:testDirectMintSameAtWalletGasWithRegistry()` | gas: 3392321 |
| `SeatPortraitsDelegateTest:testDirectMintStillRequiresOwnerEvenIfDelegated()` | gas: 251000 |
| `SeatPortraitsDelegateTest:testDirectMintWithNoCodeAtRegistry()` | gas: 702799 |
| `SeatPortraitsDelegateTest:testDirectMintWithRegistryPresentNeverCallsRegistry()` | gas: 590950 |
| `SeatPortraitsDelegateTest:testFuzzDelegatedMint(address,address,uint256,uint256,uint256)` | runs: 512, μ: 1127746, ~: 1126399 |
| `SeatPortraitsDelegateTest:testFuzzRightsSpecificNeverCounts(bytes32,uint256)` | runs: 256, μ: 302308, ~: 295367 |
| `SeatPortraitsDelegateTest:testFuzzWrongVaultNotSeatHolder(address,uint256)` | runs: 256, μ: 280753, ~: 281756 |
| `SeatPortraitsDelegateTest:testMintAsDelegateRejectsETH()` | gas: 341945 |
| `SeatPortraitsDelegateTest:testMintsToVaultWithoutReceiverHook()` | gas: 936988 |
| `SeatPortraitsDelegateTest:testNewHolderMintsKeeperTwoDirectAfterDelegated()` | gas: 868730 |
| `SeatPortraitsDelegateTest:testNewHoldersDelegateMintsKeeperTwo()` | gas: 978278 |
| `SeatPortraitsDelegateTest:testNoAllowanceRevertsEvenIfVaultApproved()` | gas: 612066 |
| `SeatPortraitsDelegateTest:testNoRemintAfterVaultBurnsDelegatedPrint()` | gas: 696268 |
| `SeatPortraitsDelegateTest:testNotDelegateContractScopeForAnotherContract()` | gas: 395638 |
| `SeatPortraitsDelegateTest:testNotDelegateDelegationFromAnotherWallet()` | gas: 542699 |
| `SeatPortraitsDelegateTest:testNotDelegateDelegationToAnotherDelegate()` | gas: 542919 |
| `SeatPortraitsDelegateTest:testNotDelegateNoCodeAtRegistry()` | gas: 258911 |
| `SeatPortraitsDelegateTest:testNotDelegateNoDelegation()` | gas: 97653 |
| `SeatPortraitsDelegateTest:testNotDelegatePrecedesArtProof()` | gas: 57592 |
| `SeatPortraitsDelegateTest:testNotDelegateRegistryReturnsDirtyTrue()` | gas: 185594 |
| `SeatPortraitsDelegateTest:testNotDelegateRegistryReturnsEmpty()` | gas: 194376 |
| `SeatPortraitsDelegateTest:testNotDelegateRegistryReturnsShort()` | gas: 196522 |
| `SeatPortraitsDelegateTest:testNotDelegateRegistryReturnsTwo()` | gas: 195459 |
| `SeatPortraitsDelegateTest:testNotDelegateRegistryReverts()` | gas: 203928 |
| `SeatPortraitsDelegateTest:testNotDelegateRevokedAll()` | gas: 293532 |
| `SeatPortraitsDelegateTest:testNotDelegateRevokedContract()` | gas: 298322 |
| `SeatPortraitsDelegateTest:testNotDelegateRevokedERC721()` | gas: 322145 |
| `SeatPortraitsDelegateTest:testNotDelegateRightsOnlyAllScopes()` | gas: 620647 |
| `SeatPortraitsDelegateTest:testNotDelegateTokenScopeForAnotherContract()` | gas: 289290 |
| `SeatPortraitsDelegateTest:testNotDelegateTokenScopeForAnotherSeat()` | gas: 661715 |
| `SeatPortraitsDelegateTest:testNotSeatHolderMalformedIdentity()` | gas: 748398 |
| `SeatPortraitsDelegateTest:testNotSeatHolderPrecedesNotDelegate()` | gas: 85741 |
| `SeatPortraitsDelegateTest:testNotSeatHolderSeatNotMinted()` | gas: 252337 |
| `SeatPortraitsDelegateTest:testNotSeatHolderVaultDoesNotOwnSeat()` | gas: 252462 |
| `SeatPortraitsDelegateTest:testNotSeatHolderVaultZero()` | gas: 166384 |
| `SeatPortraitsDelegateTest:testNotSeatHolderWhenDelegateOwnsSeat()` | gas: 319416 |
| `SeatPortraitsDelegateTest:testOneDelegateTwoVaults()` | gas: 1222783 |
| `SeatPortraitsDelegateTest:testOneDelegateTwoVaultsSameSeat()` | gas: 1018004 |
| `SeatPortraitsDelegateTest:testReentrantRegistryChangesNothing()` | gas: 1024868938 |
| `SeatPortraitsDelegateTest:testRegistryIsStaticcalled()` | gas: 1040471188 |
| `SeatPortraitsDelegateTest:testRegistryUsesFirstWordWhenReturnHasTrailingData()` | gas: 500840 |
| `SeatPortraitsDelegateTest:testSeatMovedOldOwnersDelegate()` | gas: 414005 |
| `SeatPortraitsDelegateTest:testSeatMovedOldOwnersDelegateTokenScope()` | gas: 439254 |
| `SeatPortraitsDelegateTest:testSeatOutOfRange()` | gas: 251240 |
| `SeatPortraitsDelegateTest:testShortAllowanceReverts()` | gas: 663201 |
| `SeatPortraitsDelegateTest:testShortBalanceReverts()` | gas: 668867 |
| `SeatPortraitsDelegateTest:testUnexpectedArtProofOnProvenSeat()` | gas: 989400 |
| `SeatPortraitsDelegateTest:testVaultCallingItselfStillAsksRegistry()` | gas: 695186 |
| `SeatPortraitsDelegateTest:testWrongAck()` | gas: 699969 |
| `SeatPortraitsDelegateVaultRevertGasTest:testGas_mintAsDelegate_revertsAlreadyMinted()` | gas: 226508 |
| `SeatPortraitsDelegateVaultRevertGasTest:testGas_mintAsDelegate_revertsNotSeatHolder()` | gas: 311513 |
| `SeatPortraitsDelegateVaultRevertGasTest:testGas_mintAsDelegate_revertsNotSeatHolderForUnmintedSeat()` | gas: 311389 |
| `SeatPortraitsDelegateViewGasTest:testGas_DELEGATE_REGISTRY()` | gas: 15059 |
| `SeatPortraitsDelegateViewGasTest:testGas_burn_delegatedPrintByVault()` | gas: 99263 |
| `SeatPortraitsDelegateViewGasTest:testGas_burn_revertsForDelegate()` | gas: 78955 |
| `SeatPortraitsDelegateViewGasTest:testGas_hasMinted_vaultOfDelegatedPrint()` | gas: 29853 |
| `SeatPortraitsDelegateViewGasTest:testGas_tokenURI_delegatedPrint()` | gas: 107341 |
| `SeatPortraitsFirstEverMintGasTest:testGas_mint_firstMintOfCollection()` | gas: 539108 |
| `SeatPortraitsFreeTokenMintGasTest:testGas_mint_alreadyProvenSeat_freeToken()` | gas: 272106 |
| `SeatPortraitsFreeTokenMintGasTest:testGas_mint_firstMintOfSeat_freeToken()` | gas: 420376 |
| `SeatPortraitsFullTreeGasTest:testGas_mint_firstMintOfSeat_elevenSiblingProof()` | gas: 558144 |
| `SeatPortraitsFullTreeGasTest:testGas_mint_firstMintOfSeat_tenSiblingProof()` | gas: 543228 |
| `SeatPortraitsGasTest:testGasAlreadyProvenMint()` | gas: 217488 |
| `SeatPortraitsGasTest:testGasFirstMint()` | gas: 319592 |
| `SeatPortraitsGasTest:testGasTokenURI()` | gas: 73194 |
| `SeatPortraitsInvariantTest:invariant_NoIMDOrETHHeldAndSupplyMatchesHistory()` | runs: 256, calls: 16384, reverts: 0 |
| `SeatPortraitsKeeperHistoryGasTest:testGas_keeperCount_fiftyKeepers()` | gas: 17157 |
| `SeatPortraitsKeeperHistoryGasTest:testGas_keepersOf_fiftyKeepers()` | gas: 142450 |
| `SeatPortraitsKeeperHistoryGasTest:testGas_mint_fiftyFirstKeeper()` | gas: 299209 |
| `SeatPortraitsKeeperHistoryGasTest:testGas_tokenURI_fiftiethKeeper()` | gas: 92882 |
| `SeatPortraitsMintGasTest:testGas_mint_alreadyProvenSeat()` | gas: 343269 |
| `SeatPortraitsMintGasTest:testGas_mint_firstMintOfSeat()` | gas: 483636 |
| `SeatPortraitsMintGasTest:testGas_mint_firstMintOfSeatByWalletHoldingAPrint()` | gas: 445521 |
| `SeatPortraitsMintGasTest:testGas_mint_firstMintOfSeatZero()` | gas: 440552 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsAlreadyMinted()` | gas: 166070 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsInvalidAcknowledgement()` | gas: 242248 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsInvalidArtProof()` | gas: 253645 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsNotSeatHolder()` | gas: 250652 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsNotSeatHolderForUnmintedSeat()` | gas: 251010 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsOnMissingAllowance()` | gas: 474051 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsSeatOutOfRange()` | gas: 163520 |
| `SeatPortraitsMintRevertGasTest:testGas_mint_revertsUnexpectedArtProof()` | gas: 252595 |
| `SeatPortraitsSoulboundGasTest:testGas_approve_alwaysReverts()` | gas: 103474 |
| `SeatPortraitsSoulboundGasTest:testGas_safeTransferFromWithData_alwaysReverts()` | gas: 128108 |
| `SeatPortraitsSoulboundGasTest:testGas_safeTransferFrom_alwaysReverts()` | gas: 104180 |
| `SeatPortraitsSoulboundGasTest:testGas_setApprovalForAll_alwaysReverts()` | gas: 107442 |
| `SeatPortraitsSoulboundGasTest:testGas_transferFrom_alwaysReverts()` | gas: 103828 |
| `SeatPortraitsTest:testAllTransferAndApprovalPathsRevert()` | gas: 518308 |
| `SeatPortraitsTest:testAlreadyProvenSeatRejectsEitherHashOrAnyProof()` | gas: 589880 |
| `SeatPortraitsTest:testApprovedIdentityOperatorCannotMint()` | gas: 276750 |
| `SeatPortraitsTest:testBurnPreservesHistoryAndOnlyPrintOwnerCanBurn()` | gas: 986834 |
| `SeatPortraitsTest:testContractSeatHolderCanMintWithoutReceiverHook()` | gas: 760792 |
| `SeatPortraitsTest:testEtherCannotBeSentWithMintOrOwnershipCalls()` | gas: 268012 |
| `SeatPortraitsTest:testFalseERC20ReturnRollsBackBothPaymentsAndMint()` | gas: 470247 |
| `SeatPortraitsTest:testFuzzMintSplit(uint256,uint256,address)` | runs: 256, μ: 1459943, ~: 1462066 |
| `SeatPortraitsTest:testFuzzOutOfRangeSeatReverts(uint256)` | runs: 256, μ: 92106, ~: 92022 |
| `SeatPortraitsTest:testHolderCanMintAndBothEventsAndPaymentsAreExact()` | gas: 545111 |
| `SeatPortraitsTest:testInterfaceSupport()` | gas: 34210 |
| `SeatPortraitsTest:testInvalidArtProofsLeaveSeatUnproven()` | gas: 417823 |
| `SeatPortraitsTest:testKeptReportsBurnedShareNotPayeeShareAtOddPrices()` | gas: 698889 |
| `SeatPortraitsTest:testLaterMintWithShortAllowancePreservesFirstPrintAndCanBeRetried()` | gas: 1068393 |
| `SeatPortraitsTest:testMalformedIdentityOwnerResponseCannotAuthorizeMint()` | gas: 257940 |
| `SeatPortraitsTest:testNewSeatHolderMintsKeeperTwoAtSamePrice()` | gas: 885049 |
| `SeatPortraitsTest:testNonHolderCannotMintEvenWithValidProof()` | gas: 171247 |
| `SeatPortraitsTest:testOddPriceGivesExtraWeiToPayee()` | gas: 480255 |
| `SeatPortraitsTest:testOneWalletCanMintDifferentSeats()` | gas: 693529 |
| `SeatPortraitsTest:testOneWeiPriceSendsBothPaymentsDirectlyFromMinter()` | gas: 470169 |
| `SeatPortraitsTest:testOwnerCanOnlyLowerPriceAndMayLowerToZero()` | gas: 540416 |
| `SeatPortraitsTest:testOwnershipTransferAndRenounce()` | gas: 278924 |
| `SeatPortraitsTest:testReentrantFirstMintFromPaymentHookCannotMintSameSeatTwice()` | gas: 1586093 |
| `SeatPortraitsTest:testReentrantLaterMintFromPaymentHookCannotMintSameSeatTwice()` | gas: 1724269 |
| `SeatPortraitsTest:testSameWalletCannotMintTwice()` | gas: 429813 |
| `SeatPortraitsTest:testShortAllowanceRollsBackBothPaymentsAndMint()` | gas: 902738 |
| `SeatPortraitsTest:testShortBalanceRollsBackBothPaymentsAndMint()` | gas: 508297 |
| `SeatPortraitsTest:testSoladyHandoverEntryPointsAreDisabled()` | gas: 84860 |
| `SeatPortraitsTest:testTokenURIContainsExactJSONAndHashes()` | gas: 1041489 |
| `SeatPortraitsTest:testTokenViewsRejectUnmintedToken()` | gas: 58095 |
| `SeatPortraitsTest:testUnmintedIdentitySeatRevertsEvenWithValidProof()` | gas: 172701 |
| `SeatPortraitsTest:testWrongAcknowledgementReverts()` | gas: 162768 |
| `SeatPortraitsViewGasTest:testGas_DISCLAIMER()` | gas: 17663 |
| `SeatPortraitsViewGasTest:testGas_artBase()` | gas: 23205 |
| `SeatPortraitsViewGasTest:testGas_artRoot()` | gas: 17629 |
| `SeatPortraitsViewGasTest:testGas_balanceOf()` | gas: 19968 |
| `SeatPortraitsViewGasTest:testGas_burnSink()` | gas: 17937 |
| `SeatPortraitsViewGasTest:testGas_externalBase()` | gas: 21426 |
| `SeatPortraitsViewGasTest:testGas_getApproved()` | gas: 19421 |
| `SeatPortraitsViewGasTest:testGas_hasMinted()` | gas: 19287 |
| `SeatPortraitsViewGasTest:testGas_hashesOf()` | gas: 24345 |
| `SeatPortraitsViewGasTest:testGas_identity()` | gas: 17674 |
| `SeatPortraitsViewGasTest:testGas_imd()` | gas: 18438 |
| `SeatPortraitsViewGasTest:testGas_isApprovedForAll()` | gas: 22527 |
| `SeatPortraitsViewGasTest:testGas_isProven()` | gas: 17435 |
| `SeatPortraitsViewGasTest:testGas_keeperCount()` | gas: 17985 |
| `SeatPortraitsViewGasTest:testGas_keeperIndexOf()` | gas: 22626 |
| `SeatPortraitsViewGasTest:testGas_keepersOf()` | gas: 23637 |
| `SeatPortraitsViewGasTest:testGas_locked()` | gas: 17790 |
| `SeatPortraitsViewGasTest:testGas_name()` | gas: 19095 |
| `SeatPortraitsViewGasTest:testGas_owner()` | gas: 18063 |
| `SeatPortraitsViewGasTest:testGas_ownerOf()` | gas: 19692 |
| `SeatPortraitsViewGasTest:testGas_ownershipHandoverExpiresAt()` | gas: 20349 |
| `SeatPortraitsViewGasTest:testGas_payee()` | gas: 18443 |
| `SeatPortraitsViewGasTest:testGas_price()` | gas: 17403 |
| `SeatPortraitsViewGasTest:testGas_seatOf()` | gas: 20103 |
| `SeatPortraitsViewGasTest:testGas_supportsInterface()` | gas: 15363 |
| `SeatPortraitsViewGasTest:testGas_symbol()` | gas: 19513 |
| `SeatPortraitsViewGasTest:testGas_tokenURI()` | gas: 364224 |
| `SeatPortraitsViewGasTest:testGas_totalSupply()` | gas: 17051 |
| `SeatPortraitsWalletGasTest:testAlreadyProvenMintDoesSameWorkAtWalletGas()` | gas: 3610310 |
| `SeatPortraitsWalletGasTest:testFirstMintDoesSameWorkAtWalletGas()` | gas: 3120560 |
| `TestHelperContractsGasTest:testGas_ContractKeeper_mintPortrait()` | gas: 508445 |
| `TestHelperContractsGasTest:testGas_HookIMD_allowance()` | gas: 21027 |
| `TestHelperContractsGasTest:testGas_HookIMD_approve()` | gas: 97050 |
| `TestHelperContractsGasTest:testGas_HookIMD_balanceOf()` | gas: 19036 |
| `TestHelperContractsGasTest:testGas_HookIMD_mint()` | gas: 76757 |
| `TestHelperContractsGasTest:testGas_HookIMD_transferFrom()` | gas: 137712 |
| `TestHelperContractsGasTest:testGas_ReentrantKeeper_alreadyMintedReverts()` | gas: 16653 |
| `TestHelperContractsGasTest:testGas_ReentrantKeeper_attempts()` | gas: 16768 |
| `TestHelperContractsGasTest:testGas_ReentrantKeeper_mintPortrait()` | gas: 862302 |
| `TestHelperContractsGasTest:testGas_ReentrantKeeper_onPay()` | gas: 91049 |
| `TestHelperContractsGasTest:testGas_ReentrantKeeper_successes()` | gas: 16538 |
