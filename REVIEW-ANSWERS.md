# Review answers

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
