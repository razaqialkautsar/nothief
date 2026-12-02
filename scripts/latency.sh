#!/usr/bin/env bash
# Latency report (PRD.md M14, gate G5): origin event -> callback, from block timestamps. Read-only.
#
# Input: a CSV file, one alarm per line, no header. Lines starting with # are skipped.
#   label,origin_chain,origin_tx,callback_chain,callback_tx
#   chain is one of: base, eth, lasna
# Example line:
#   g1-run2,base,0x7e25...dc03,base,0x771b...d392
#
# Usage, from the repo root (RPC URLs come from .env):
#   bash scripts/latency.sh docs/latency-runs.csv
#
# Output: one line per alarm with both block timestamps and the difference in seconds, then n, p50, p95, min, max.
# Percentiles use the nearest-rank method. Block timestamps are whole seconds on all three chains, so each value
# is accurate to about one second. When origin and callback are on different chains, the value also includes any
# clock difference between those chains.
set -u

FILE=${1:?CSV file}
cd "$(dirname "$0")/.." || exit 1
set -a; . ./.env; set +a

rpc_for() {
  case "$1" in
    base) echo "${BASE_SEPOLIA_RPC_URL:?}" ;;
    eth) echo "${ETH_SEPOLIA_RPC_URL:?}" ;;
    lasna) echo "${LASNA_RPC_URL:?}" ;;
    *) return 1 ;;
  esac
}

# Prints the block timestamp of a mined tx. Fails if the tx is unknown or reverted.
tx_time() {
  local rpc receipt block
  rpc=$(rpc_for "$1") || { echo "unknown chain: $1" >&2; return 1; }
  # A raw receipt call returns null for an unknown tx; `cast receipt` would wait for it instead.
  receipt=$(cast rpc eth_getTransactionReceipt "$2" --rpc-url "$rpc" 2>/dev/null) || { echo "rpc error: $2" >&2; return 1; }
  [[ "$receipt" == null ]] && { echo "tx not found: $2" >&2; return 1; }
  [[ "$receipt" == *'"status":"0x1"'* ]] || { echo "tx reverted: $2" >&2; return 1; }
  block=$(echo "$receipt" | grep -oE '"blockNumber":"0x[0-9a-f]+"' | head -1 | cut -d'"' -f4)
  cast block "$(( block ))" --field timestamp --rpc-url "$rpc"
}

values=()
while IFS=, read -r label ochain otx cchain ctx; do
  [[ -z "${label// }" || "$label" == \#* ]] && continue
  ctx=${ctx%$'\r'}
  t0=$(tx_time "$ochain" "$otx") || { echo "$label: skipped" >&2; continue; }
  t1=$(tx_time "$cchain" "$ctx") || { echo "$label: skipped" >&2; continue; }
  d=$(( t1 - t0 ))
  values+=("$d")
  echo "$label origin=$ochain@$t0 callback=$cchain@$t1 latency=${d}s"
done < "$FILE"

n=${#values[@]}
if (( n == 0 )); then echo "n=0"; exit 1; fi
mapfile -t sorted < <(printf '%s\n' "${values[@]}" | sort -n)
# Nearest rank: the value at position ceil(p/100 * n), 1-based.
rank() { local r=$(( ($1 * n + 99) / 100 )); (( r < 1 )) && r=1; echo "${sorted[$(( r - 1 ))]}"; }
echo "n=$n p50=$(rank 50)s p95=$(rank 95)s min=${sorted[0]}s max=${sorted[$(( n - 1 ))]}s"
