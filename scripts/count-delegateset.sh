#!/usr/bin/env bash
# Gate G1 (iv): counts `DelegateSet` logs from the LayerZero EndpointV2 over the most recent blocks of a testnet.
# Read-only (eth_getLogs, eth_blockNumber, eth_getBlockByNumber). Sends no transaction.
#
# Usage, from the repo root (RPC URLs come from .env):
#   bash scripts/count-delegateset.sh base 18000 200    # Base Sepolia, last 18,000 blocks, 200 per request
#   bash scripts/count-delegateset.sh eth 7200 1000     # Ethereum Sepolia, last 7,200 blocks, 1,000 per request
#
# The chunk size must fit the RPC's eth_getLogs range limit (sepolia.base.org allows 200 blocks per request).
# A chunk that fails is reported on stderr and counted in failedChunks; the total then undercounts.
set -u

CHAIN=${1:?chain: base or eth}
BLOCKS=${2:?number of blocks}
CHUNK=${3:?blocks per request}

cd "$(dirname "$0")/.." || exit 1
set -a; . ./.env; set +a

case "$CHAIN" in
  base) RPC=${BASE_SEPOLIA_RPC_URL:?}; EXPECTED_ID=84532 ;;
  eth) RPC=${ETH_SEPOLIA_RPC_URL:?}; EXPECTED_ID=11155111 ;;
  *) echo "chain must be base or eth" >&2; exit 1 ;;
esac

# Testnet only (CLAUDE.md section 2.4).
ID=$(cast chain-id --rpc-url "$RPC")
if [[ "$ID" != "$EXPECTED_ID" ]]; then echo "RPC chain ID $ID, expected $EXPECTED_ID" >&2; exit 1; fi

# LayerZero EndpointV2 on Base Sepolia and Ethereum Sepolia (PRD.md section 7.1) and the DelegateSet topic0
# (PRD.md section 20.2).
ENDPOINT=0x6EDCE65403992e310A62460808c4b910D972f10f
TOPIC0=0x6ee10e9ed4d6ce9742703a498707862f4b00f1396a87195eb93267b3d7983981

# Stay a few blocks behind the head: load-balanced RPCs can reject a range that one node has not reached yet.
HEAD=$(( $(cast block-number --rpc-url "$RPC") - 5 ))
FROM=$(( HEAD - BLOCKS + 1 ))
total=0; failed=0; senders=""

for (( s = FROM; s <= HEAD; s += CHUNK )); do
  e=$(( s + CHUNK - 1 )); (( e > HEAD )) && e=$HEAD
  filter="{\"address\":\"$ENDPOINT\",\"topics\":[\"$TOPIC0\"],\"fromBlock\":\"$(printf '0x%x' $s)\",\"toBlock\":\"$(printf '0x%x' $e)\"}"
  if ! out=$(timeout 60 cast rpc --rpc-url "$RPC" eth_getLogs "$filter" 2>&1) || [[ "$out" != \[* ]]; then
    failed=$(( failed + 1 ))
    echo "chunk $s-$e failed: $(echo "$out" | head -1 | sed -E 's#https?://[^ "]+#<rpc>#g' | cut -c1-120)" >&2
    continue
  fi
  total=$(( total + $(echo "$out" | grep -o '"logIndex"' | wc -l) ))
  # DelegateSet(address sender, address delegate): the sender is the low 20 bytes of the first data word.
  senders+=$(echo "$out" | grep -oE '"data":"0x[0-9a-f]{64}' | cut -c35-74 | sed 's/^/0x/')$'\n'
done

t0=$(cast block "$FROM" --field timestamp --rpc-url "$RPC")
t1=$(cast block "$HEAD" --field timestamp --rpc-url "$RPC")
unique=$(echo "$senders" | grep . | sort -u | wc -l)
echo "chainId=$ID blocks=$FROM-$HEAD ($BLOCKS) seconds=$(( t1 - t0 )) delegateSet=$total uniqueSenders=$unique failedChunks=$failed"
