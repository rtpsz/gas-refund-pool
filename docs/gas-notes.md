# Gas and storage notes

## Accounting model

The contract separates reported gas from settled value. `gasSpent` is cumulative and monotonic. `gasRefunded` records the gas units already reimbursed, and `refundedWei` records the native currency paid. The difference `gasSpent - gasRefunded` is the only balance eligible for a future refund.

The pool balance is tracked independently in `poolBalance`. It increases on `fundPool()` and decreases on `refund()` and `withdrawUnused()`. `totalGasSpent` and `totalRefunded` are aggregate counters for monitoring.

## Refund arithmetic

For an account with unrefunded gas `g`, rate `r`, and cap `c`:

```text
full = g * r
paid = min(full, c)
gasUsed = paid / r
```

The contract pays `paid` and increments `gasRefunded` by `gasUsed`. If `c < r`, a single gas unit cannot be paid, so the refund reverts with `RefundCapTooSmall`. A partial refund leaves the remaining gas eligible for a later call.

## Storage layout

`Account` stores four `uint256` fields and one `bool`. The boolean is packed only if the preceding field leaves room; with a full `uint256` before it, it occupies its own slot. `_users` is an append-only address array. `_receipts` is an append-only receipt array. The mapping `_accounts` is the primary lookup.

The append-only arrays make receipt lookup deterministic. They also mean storage grows with the number of distinct users and refunds; this is acceptable for a small pool but not for an unbounded user set.

## Events

`GasRecorded` carries the user, the incremental gas amount, the cumulative gas total, and the timestamp. `RefundPaid` carries the receipt id, the gas amount consumed, the value paid, and the timestamp. Off-chain indexers can reconstruct balances from these two events plus `PoolFunded` and `PoolWithdrawn`.

## Event replay

An indexer can rebuild an account by summing `GasRecorded.gasAmount` for the user and subtracting `RefundPaid.gasAmount` for the same user. `refundedWei` should equal the sum of `RefundPaid.refundAmount`. The receipt id is the array index at emission time.

## Operational bounds

`maxGasPerRecord` limits single-call reporting. `maxRefundPerCall` limits value movement per refund. The admin can pause recording and refunds without pausing funding. The admin is immutable; a replacement pool requires a new deployment.
