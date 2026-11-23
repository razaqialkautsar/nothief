# Demo video outline (under 3 minutes)

Status: DRAFT outline. No recording yet. Owner: Raka. Source: `PRD.md` §4.1, §7.6, §19 and `CLAUDE.md` §2.2.

Timings are a plan [Opinion]. Every number shown on screen must come from our own run or a cited source. Fill the
blanks below only from `docs/tx-hashes.md` and `docs/latency-report.md`.

## Order [Opinion, `PRD.md` §7.6]

GriffinAI data, The Sandbox data, scenario (b), scenario (a), false alarm and re-entry.

## Segments

| Time | Segment | On screen | Claim limit |
|---|---|---|---|
| 0:00-0:20 | Hook and one-liner | One-liner: "When a token's bridge config is hijacked, your tokens exit to stablecoin automatically: no bot, no server, no issuer permission." | No claim beyond the one-liner |
| 0:20-0:50 | Two real incidents | GriffinAI: `setPeer` then fake mint, 1,344 s on BSC. The Sandbox: `DelegateSet` then fake mint, 24 s on Base, no `setPeer`. Block explorer links | Only these two are claimed as covered. Do not quote SAND minted amounts. Other incidents are not shown as protected |
| 0:50-1:30 | Scenario (b) drill | Holder registers, team swaps the peer, reactive tx, callback, USDC arrives in the holder wallet. Unregistered comparison wallet next to it | Label: "Drill on testnet, played by the team" |
| 1:30-2:05 | Scenario (a) drill | Peer swapped on chain X, fake tokens bridged to Base, exit on Base | Only if G2 passes both ways. Say the bridging step is the team's choice, since testnet has no natural arbitrage. Call it a "plausible variant" unless Yala is verified |
| 2:05-2:40 | Honest limits | Ordering B shown even if not caught. False alarm and one-click re-entry. Latency table (p50, p95, n) | Latency only from our own timestamped runs (G5) |
| 2:40-2:55 | Close | Repo link, contract addresses, "judges can run the drill themselves" | Say self-serve drill only if M13 shipped |

## Open items

- Language, voice-over, who speaks, recording and editing tools, video hosting: team decision (see `.context` gaps 3-5).
- Segment 2:05-2:40 waits for G5. Segment 1:30-2:05 waits for G2 and the Yala check.
- Drill (delegate) shows only the signal, not The Sandbox `approveAndCall` bug (`PRD.md` §7.6).
- Do not claim personal use of OFT tokens (`PRD.md` §4.4).
