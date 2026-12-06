# Review answers

## Delegated mint review

All five findings reproduced. The collection already implemented the specified mint behavior. All 212 original non-invariant tests passed on each of the three deliberately altered copies with the verifier seed.

| Finding | Reproduction and resolution |
| --- | --- |
| `c3b74efe` · Direct mint event | The delegate tests passed with an unconditional `MintedByDelegate` emit. The direct-mint test now records the collection's logs and rejects that event signature. It fails on the unconditional emit. |
| `556b8fb1` · Registry return word | Checking only the low byte passed the existing delegate tests. New tests require `NotDelegate()` for both `257` and `(1 << 255) \| 1`. For a two-word response they reject `(257, 1)` and accept `(1, 257)`, pinning the first word as the decision. Both tests fail against the low-byte check. |
| `1e05a75c` · Payment event order | Moving the delegate event after both payments passed the existing delegate tests. Each scope test now requires the collection's delegate event to precede both IMD transfer logs. All six scope and price cases detect a late emit. |
| `6e96491d` · Gas snapshot | The original snapshot check reported 2,097,268 gas for `testDeployScriptUsesArgumentsAndExplicitOwner` against a baseline of 1,819,121, and lacked the delegate tests. Regenerated all 219 rows from a clean offline build with `forge snapshot --offline` and Foundry's default snapshot seed. Both `forge snapshot --offline --check` and the review's `--no-match-contract Invariant` check compare against this file. |
| `5d7832c6` · Registry provenance | Compared all five vendored files with the pinned commit. Only `RegistryOps.sol` was byte-identical. All five matched after stripping whitespace. Corrected the attribution in both delegate test headers. [Pinned registry source](https://github.com/delegatexyz/delegate-registry/tree/acc2674c185e8588d924a88ba91be38d79ad9e6d/src) |

The verifier seed also reproduced the earlier fixture failure. One payer exhausted its 10 mock IMD on the fifth 2-IMD mint. The fixture now funds and approves each payer for all four seats across five vaults, or 40 mock IMD. A unit test shares the invariant fixture, has one delegate pay for all 20 prints, and checks its final balance, allowance and total spend. It also runs when the snapshot check filters out invariant contracts.

The offline build and formatting check passed. Foundry reported 217 passing tests with the verifier seed `0x089a49144e798bcff86af2b020ea5b2b19587138301adb5dfffd32237da0aa2d` and again with seed `0x2` on a clean source export. Slither returned the same 10 high and 10 medium diagnostics on the original and reviewed contracts. All 10 high diagnostics point to assembly in the protected Solady dependency.

## Parent mint review

Both findings are test gaps, and both hold. Neither needed a contract change: `src/SeatPortraits.sol`
is untouched. Each got a regression test in `test/SeatPortraits.t.sol`, and each test was checked
against the mutant the finding describes, in a throwaway copy outside the repository.

## a757cbc3 — no test pins the checks-effects-interactions order of `mint`

**Holds.** With the two `safeTransferFrom` calls moved above `seat.keepers.push(msg.sender)`, the
original 40 tests still passed, including the invariant run.

Added:

- `HookIMD`, a payment token whose `transferFrom` calls `from.onPay()` when the payer has code.
- `ReentrantKeeper`, a seat holder that repeats its own `mint` call from inside each payment hook
  and counts the attempts, the successes and the `AlreadyMinted` reverts.
- `testReentrantFirstMintFromPaymentHookCannotMintSameSeatTwice`: first mint of a seat.
- `testReentrantLaterMintFromPaymentHookCannotMintSameSeatTwice`: a mint on an already-proven seat
  (zero hashes, empty proof), so the second branch of `mint` is pinned too.

The keeper is funded with two prices and an unlimited allowance, so only the collection can stop a
second print. Both tests assert two re-entry attempts (one per transfer), zero successes, two
`AlreadyMinted` reverts, `balanceOf(keeper) == 1`, one entry for the keeper in `keepersOf(0)`, the
expected `totalSupply`, no next token id, exactly one price paid, and no IMD or ETH held.

| Code | Result |
| --- | --- |
| Current contract | both pass |
| Mutant (transfers before effects) | both fail with `re-entrant mint succeeded: 1 != 0`; the other 41 tests pass |

## 599aac0e — `Kept.burned` is only asserted at an even price

**Holds.** With `emit Kept(..., pricePaid, pricePaid - burned)`, the original 40 tests still passed.

Added `testKeptReportsBurnedShareNotPayeeShareAtOddPrices`, which checks the full event with
`vm.expectEmit(true, true, true, true)` at two odd prices:

- price `2e18 - 1`, first mint: `Kept(0, alice, 1, 1, 1999999999999999999, 999999999999999999)`
- price `1`, later mint by the next holder: `Kept(0, bob, 2, 2, 1, 0)`

| Code | Result |
| --- | --- |
| Current contract | passes |
| Mutant (payee share emitted) | fails; the other 42 tests pass |

## Suite

`forge test` with `FOUNDRY_FUZZ_SEED=0x258a7c604e4ecf43d19d496a3e7246017ed6d715704735aece7ae6334e9f2cb7`:
43 passed, 0 failed (40 before, plus the 3 above).

## Scope

The diff is `test/SeatPortraits.t.sol` (additions only) and this file. The existing tests, mocks,
fixture, contract, deploy script, README and build configuration are unchanged.
