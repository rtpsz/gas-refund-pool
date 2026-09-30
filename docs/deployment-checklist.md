# Deployment checklist

## Before deployment

- Pin `solc` to `0.8.20` or newer within the `^0.8.20` range.
- Decide the initial `refundRateWeiPerGas`; a zero rate disables refunds until updated.
- Choose `maxGasPerRecord` and `maxRefundPerCall` from expected relay volume and pool size.
- Confirm the admin address is a controlled account; the role is immutable.

## Deployment

- Deploy `GasRefundPool` with the three constructor arguments.
- Verify the source against the deployed bytecode.
- Record the deployed address and constructor arguments in the release notes.

## After deployment

- Fund the pool with `fundPool()` or a plain native transfer.
- Record a small test amount from a non-admin account.
- Call `quoteRefund()` and compare the result with the expected rate and cap.
- Call `refund()` and confirm the `RefundPaid` event and receipt entry.
- Confirm `poolBalance` decreased by the paid amount.

## Ongoing checks

- Monitor `poolBalance` against outstanding `gasSpent - gasRefunded` liabilities.
- Pause the contract if the rate or caps need review.
- Keep the event schema and indexer mappings in sync with the deployed ABI.

## Incident response

- Pause recording and refunds with `setPaused(true)`.
- Use `withdrawUnused()` only for deliberate recovery; it reduces refund capacity.
- Publish the incident window and affected receipts from event logs.
