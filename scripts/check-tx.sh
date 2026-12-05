#!/usr/bin/env bash
# Checks one tx for docs/gates.md: status, block, block timestamp, gas used, and every log decoded. Read-only.
#
# Usage, from the repo root (RPC URLs come from .env when it exists):
#   bash scripts/check-tx.sh <chain> <tx hash> [<tx hash> ...]
#   chain is one of: base, eth, lasna
#
# Event names and arguments come from the Foundry artifacts of our contracts (run `forge build` in contracts/ first),
# plus the Uniswap v3 `Swap` and EndpointV2 `DelegateSet` events. Emitters are labelled from deployments/*.json.
# Unknown events print their raw topics and data. Exits non-zero if any tx is unknown or reverted.
set -u

CHAIN=${1:?chain: base, eth or lasna}
shift
(( $# > 0 )) || { echo "usage: $0 <chain> <tx hash> [...]" >&2; exit 1; }
cd "$(dirname "$0")/.." || exit 1
[[ -f .env ]] && { set -a; . ./.env; set +a; }
# Same public testnet RPCs as .env.example. Ethereum Sepolia has no default: set ETH_SEPOLIA_RPC_URL.
: "${BASE_SEPOLIA_RPC_URL:=https://sepolia.base.org}"
: "${LASNA_RPC_URL:=https://lasna-rpc.rnk.dev/}"

case "$CHAIN" in
  base) RPC=${BASE_SEPOLIA_RPC_URL:?}; WANT=84532 ;;
  eth) RPC=${ETH_SEPOLIA_RPC_URL:?}; WANT=11155111 ;;
  lasna) RPC=${LASNA_RPC_URL:?}; WANT=5318007 ;;
  *) echo "unknown chain: $CHAIN" >&2; exit 1 ;;
esac
GOT=$(cast chain-id --rpc-url "$RPC") || exit 1
[[ "$GOT" == "$WANT" ]] || { echo "RPC chain ID $GOT, expected $WANT" >&2; exit 1; }

# Event signature -> topic0, from the compiled contracts (forge computes the hashes).
TOPICS=$(mktemp -d)
trap 'rm -rf "$TOPICS"' EXIT
for c in AlarmReactive AlarmExecutor DemoOFT BaselineReporter AttackerPeer; do
  (cd contracts && forge inspect "$c" events --json 2>/dev/null) >"$TOPICS/$c.json" || { echo "forge inspect $c failed" >&2; exit 1; }
done
for sig in "Swap(address,address,int256,int256,uint160,uint128,int24)" "DelegateSet(address,address)"; do
  echo "{\"$sig\": \"$(cast keccak "$sig")\"}" >"$TOPICS/${sig%%(*}.json"
done

# Decodes one receipt (stdin). Args: chain, tx hash, block timestamp, topics dir, repo root.
read -r -d '' DECODE <<'PY'
import glob, json, os, sys

chain, tx, ts, topics_dir, root = sys.argv[1:6]
r = json.load(sys.stdin)

topics = {}
for path in glob.glob(os.path.join(topics_dir, "*.json")):
    for sig, t in json.load(open(path, encoding="utf-8")).items():
        topics[t.lower()] = sig

# Which args are indexed, from the artifacts' ABIs. Events not in our ABIs are listed here.
indexed = {
    "Swap(address,address,int256,int256,uint160,uint128,int24)": [True, True, False, False, False, False, False],
    "DelegateSet(address,address)": [False, False],
}
names = {
    "Swap(address,address,int256,int256,uint160,uint128,int24)":
        ["sender", "recipient", "amount0", "amount1", "sqrtPriceX96", "liquidity", "tick"],
    "DelegateSet(address,address)": ["sender", "delegate"],
}
for path in glob.glob(os.path.join(root, "contracts", "out", "*.sol", "*.json")):
    try:
        abi = json.load(open(path, encoding="utf-8")).get("abi", [])
    except (OSError, ValueError):
        continue
    for item in abi:
        if item.get("type") != "event":
            continue
        sig = item["name"] + "(" + ",".join(i["type"] for i in item["inputs"]) + ")"
        indexed.setdefault(sig, [i.get("indexed", False) for i in item["inputs"]])
        names.setdefault(sig, [i["name"] for i in item["inputs"]])

# Forge names custom types (for example `AlarmExecutor.FailureMode`) where the ABI has `uint8`: map such a signature
# to the ABI signature with the same name and argument count.
by_name = {}
for sig in indexed:
    by_name.setdefault((sig.split("(")[0], sig.count(",")), []).append(sig)
for t, sig in list(topics.items()):
    if sig not in indexed:
        same = by_name.get((sig.split("(")[0], sig.count(",")), [])
        if len(same) == 1:
            topics[t] = same[0]

labels = {}
for path in glob.glob(os.path.join(root, "deployments", "*.json")):
    d = json.load(open(path, encoding="utf-8"))
    cid = d.get("chainId")
    for name, v in (d.get("contracts") or {}).items():
        if isinstance(v, dict) and v.get("address"):
            labels[(cid, v["address"].lower())] = name
# Infrastructure, not in deployments/: CLAUDE.md section 4 (system contract) and docs/gates.md G1 (callback proxy).
labels[(5318007, "0x8888888888888888888888888888888888888888")] = "Reactive system contract"
labels[(84532, "0x476f44b11f5c942c58f4c8e3d0300e5710743585")] = "Base callback proxy"
chain_ids = {"base": 84532, "eth": 11155111, "lasna": 5318007}
cid = chain_ids[chain]


def label(addr):
    name = labels.get((cid, addr.lower()))
    return f"{addr} ({name})" if name else addr


def word(typ, w):
    v = int(w, 16)
    if typ == "address":
        return label("0x" + w[-40:])
    if typ == "bool":
        return str(v != 0)
    if typ.startswith("int"):
        bits = int(typ[3:] or 256)
        v &= (1 << bits) - 1
        return str(v - (1 << bits) if v >> (bits - 1) else v)
    if typ.startswith("uint"):
        # Hashes and topics travel as uint256: show those in hex.
        return hex(v) if v >= 1 << 160 else str(v)
    return "0x" + w


ok = r["status"] == "0x1"
print(f"{chain} {tx}")
print(f"  status {'success' if ok else 'REVERTED'}  block {int(r['blockNumber'], 16)}  timestamp {ts}  "
      f"gasUsed {int(r['gasUsed'], 16)}")
print(f"  from {label(r['from'])}  to {label(r['to']) if r.get('to') else 'create ' + label(r['contractAddress'])}")
for log in r["logs"]:
    t = log["topics"]
    sig = topics.get(t[0].lower()) if t else None
    print(f"  log {int(log['logIndex'], 16)} from {label(log['address'])}")
    if not sig or sig not in indexed:
        print(f"    topics {t}")
        print(f"    data {log['data']}")
        continue
    types = sig[sig.index("(") + 1:-1].split(",") if not sig.endswith("()") else []
    data = log["data"][2:]
    words = [data[i:i + 64] for i in range(0, len(data), 64)]
    ti, di, args = 1, 0, []
    for typ, idx, nm in zip(types, indexed[sig], names[sig]):
        dynamic = typ in ("bytes", "string") or typ.endswith("]") or typ.startswith("(")
        if idx:
            args.append(f"{nm}={'0x' + t[ti][2:] if dynamic else word(typ, t[ti][2:])}")
            ti += 1
        else:
            args.append(f"{nm}={'<dynamic>' if dynamic else word(typ, words[di])}")
            di += 1
    print(f"    {sig.split('(')[0]}  " + "  ".join(args))
sys.exit(0 if ok else 1)
PY

status=0
for TX in "$@"; do
  RECEIPT=$(cast rpc eth_getTransactionReceipt "$TX" --rpc-url "$RPC" 2>/dev/null) || { echo "rpc error: $TX" >&2; status=1; continue; }
  [[ "$RECEIPT" == null ]] && { echo "tx not found on $CHAIN: $TX" >&2; status=1; continue; }
  BLOCK=$(echo "$RECEIPT" | grep -oE '"blockNumber":"0x[0-9a-f]+"' | head -1 | cut -d'"' -f4)
  TS=$(cast block "$(( BLOCK ))" --field timestamp --rpc-url "$RPC")
  python -I -c "$DECODE" "$CHAIN" "$TX" "$TS" "$TOPICS" "$PWD" <<<"$RECEIPT" || status=1
  echo
done
exit $status
