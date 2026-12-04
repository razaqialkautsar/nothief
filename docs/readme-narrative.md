# README narrative draft (judge-facing)

Status: DRAFT. Owner: Raka. This is the text for the judge-facing README (`PRD.md` §15). It replaces nothing yet. Move
the parts into the root `README.md` once the evidence is in `docs/tx-hashes.md`. Every claim follows `docs/claim-review.md`.

## The problem

Holders of LayerZero V2 OFT tokens rely on the bridge configuration (the peer and the DVN set) staying honest. If an
attacker changes it, fake tokens can be minted on the other chain and sold for stablecoins. The holder usually sees it
too late. [Fact: GriffinAI and The Sandbox incidents, on-chain data, see `docs/claim-review.md` L9]

## What nothief does

When a peer change or delegate change is seen on chain X, a reactive contract on Reactive Network (Lasna) triggers a
callback on Base Sepolia. The callback swaps the registered holder's tokens to USDC and sends the USDC to the holder's
own address. There is no bot, no server and no issuer permission. The tokens stay in the holder's wallet until an
exit runs. [Fact: `PRD.md` §1, §5]

## Current evidence

| Gate | Result | Where |
|---|---|---|
| G1 | Passed: basic loop, keeperless progress loop, dynamic subscribe, baseline delivery | `docs/gates.md` |
| G2 | Passed both ways, Base Sepolia and Ethereum Sepolia | `docs/gates.md` |
| G6 | Passed: DemoOFT/USDC Uniswap v3 pool, swap works | `docs/gates.md` |
| Full loop with the real executor | Not yet. `docs/tx-hashes.md` has no data | Pending |
| G5 latency | Not yet measured | Pending |

## What is not claimed

- Protection for any incident other than GriffinAI (peer change) and The Sandbox (delegate change) until a full
  drill is recorded in `docs/tx-hashes.md`.
- Any latency number that is not from our own timestamped run.
- A Yala incident as a real scenario. It stays a plausible variant until Yala's post-mortem is read and cited.

## How to verify

1. Read `docs/drill-guide.md` for chains, faucets and addresses.
2. Run the drill on testnet. The steps come from the drill guide.
3. Compare the tx hashes with `docs/tx-hashes.md`.

Drills use real testnet transactions. They are played by the team or the judge. No mainnet funds are involved.
