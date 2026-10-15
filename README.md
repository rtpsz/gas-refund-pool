# gas-refund-pool

Compile the standalone contract and inspect the generated ABI:

```sh
git clone https://github.com/rtpsz/gas-refund-pool.git
cd gas-refund-pool
./scripts/compile.sh
```

Sample output:

```text
solc 0.8.20
GasRefundPool.sol:GasRefundPool
abi written to build/GasRefundPool.abi
bin written to build/GasRefundPool.bin
```

## What it does

`GasRefundPool` is a single-file accounting contract for reimbursing reported gas spend. An administrator sets a wei-per-gas rate and per-call caps, funds the pool, and either the account or an operator records gas usage. Refunds are paid in native currency and recorded as receipt entries.

The contract is intentionally standalone: it has no imports, no build-system dependency, and no token coupling. It targets solc `^0.8.20`.

## Contract surface

- `fundPool()` and `receive()` add native currency to the pool.
- `recordGas(amount)` records gas for the caller.
- `recordGasFor(user, amount)` and `recordGasBatch(users, amounts)` are admin-only.
- `refund()` pays the caller; `refundFor(user)` is admin-only.
- `quoteRefund(user)` previews the next refund under the current rate and cap.
- `accountOf`, `refundableGasOf`, `receiptAt`, `usersLength`, and `userAt` expose accounting state.
- `setRefundRate`, `setLimits`, `setPaused`, and `withdrawUnused` are admin controls.

## Events and accounting

Every state transition emits a compact event: `PoolFunded`, `PoolWithdrawn`, `GasRecorded`, `RefundPaid`, `RefundRateUpdated`, `LimitsUpdated`, or `PauseChanged`. `GasRecorded` includes the cumulative gas total, while `RefundPaid` includes the receipt id.

Accounting is cumulative. `gasSpent` never decreases; `gasRefunded` tracks the portion already reimbursed; `refundedWei` tracks value paid. A refund consumes only the unrefunded gas balance. If the computed value exceeds `maxRefundPerCall`, the contract pays a partial refund and leaves the remainder eligible for a later call.

## Integration sketch

```solidity
GasRefundPool pool = GasRefundPool(payable(address));
pool.recordGas(21000);
(uint256 gasAmount, uint256 refundAmount) = pool.quoteRefund(address(this));
pool.refund();
```

The sketch assumes the caller has already funded the pool or is using an account with a positive unrefunded balance.

## Local checks

```sh
./scripts/compile.sh
python3 -m json.tool docs/event-schema.json >/dev/null
```

The compile script writes `build/GasRefundPool.abi` and `build/GasRefundPool.bin`. The JSON schema is a small validation aid for downstream event indexers.

## Limits and notes

The pool must be funded before refunds can settle. `recordGas` rejects zero addresses, zero amounts, and amounts above `maxGasPerRecord`. Refunds revert when the rate is zero, when no gas is refundable, when the pool is short, or when the cap is too small to pay one gas unit. `withdrawUnused` is an administrative escape hatch and reduces `poolBalance` immediately.

## License

MIT. See `LICENSE`.
