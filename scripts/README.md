# scripts

Off-chain tooling (`PRD.md` §10). Owner: Aga.

- Drill runner, latency tool, funding helpers, gate experiments.
- **Not part of the protection loop.** Protection must keep working if every script stops (guardrail V6).
- Read addresses from `deployments/` and keys from `.env`. Every script that sends a tx prints the tx hash and the
  chain.

Foundry scripts (`Deploy*.s.sol`, `Drill*.s.sol`, `Gate*.s.sol`) live in `contracts/script/`.

## `wallet.sh`: testnet wallet setup

Run it in your own terminal from the repo root:

```sh
bash scripts/wallet.sh            # guided setup: .env, testnet-only key, RPC check, balances, faucet steps
bash scripts/wallet.sh balance    # balances on Ethereum Sepolia, Base Sepolia, and Reactive Lasna
bash scripts/wallet.sh lreact     # swap testnet ETH for lREACT through the Reactive faucet (asks before sending)
```

The key is written to `.env` (git-ignored) and never printed. Every RPC is checked against its testnet chain ID.
`lreact` refuses amounts above 5 ETH, because the faucet loses anything above that per tx.

## `count-delegateset.sh`: gate G1 (iv)

Counts `DelegateSet` logs from the LayerZero EndpointV2 over the most recent blocks. Read-only; RPC URLs from `.env`.

```sh
bash scripts/count-delegateset.sh base 108000 200   # Base Sepolia, last 6 hours (sepolia.base.org: 200 blocks/request)
bash scripts/count-delegateset.sh eth 7200 1000     # Ethereum Sepolia, about one day
```

Results are recorded in `docs/gates.md` (G1 (iv)).

## `latency.sh`: latency report (M14, gate G5)

Reads block timestamps for pairs of txs (origin event, then callback or delivery) and prints each latency plus n, p50,
p95, min, and max (nearest-rank percentiles). Read-only; RPC URLs from `.env`.

```sh
# CSV, no header: label,origin_chain,origin_tx,callback_chain,callback_tx   (chain: base, eth, lasna)
bash scripts/latency.sh runs.csv
```

Block timestamps are whole seconds, so each value is accurate to about one second. A pair on two different chains
also includes any clock difference between them. Unknown or reverted txs are skipped and reported on stderr.

## `check-tx.sh`: check a tx before recording it

Prints the status, block, block timestamp, gas used, and every log decoded with event names and arguments. Use it on
every hash before it goes into `docs/gates.md` or `docs/tx-hashes.md`. Read-only. Run `forge build` in `contracts/`
first: event names come from the artifacts. Emitters are labelled from `deployments/*.json`.

```sh
bash scripts/check-tx.sh base 0x903dfff3c991a4f2e25c53540a721bf787dc75c2b2dd0b2d019d987420c93269
bash scripts/check-tx.sh lasna <hash> <hash>   # several hashes on one chain
```

RPC URLs come from `.env` when it exists; Base Sepolia and Lasna fall back to the public RPCs in `.env.example`.
Ethereum Sepolia needs `ETH_SEPOLIA_RPC_URL`. Exits non-zero if a tx is unknown or reverted.
