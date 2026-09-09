#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/build"
SOLC_BIN="${SOLC_BIN:-solc}"

mkdir -p "$OUT"

if ! command -v "$SOLC_BIN" >/dev/null 2>&1; then
  echo "solc not found; set SOLC_BIN to a solc 0.8.20+ binary" >&2
  exit 1
fi

"$SOLC_BIN" --version
"$SOLC_BIN" --bin --abi "$ROOT/GasRefundPool.sol" -o "$OUT" --overwrite
echo "GasRefundPool.sol:GasRefundPool"
echo "abi written to build/GasRefundPool.abi"
echo "bin written to build/GasRefundPool.bin"
