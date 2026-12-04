# Demo video outline (under 3 minutes)

Status: DRAFT outline. No recording yet. Owner: Raka. Source: `PRD.md` §4.1, §7.6, §19 and `CLAUDE.md` §2.2.

Timings are a plan [Opinion]. Every number shown on screen must come from our own run or a cited source. Fill the
blanks below only from `docs/tx-hashes.md` and `docs/gates.md`.

## Order [Opinion, `PRD.md` §7.6]

GriffinAI data, The Sandbox data, scenario (b), scenario (a), false alarm and re-entry.

## Evidence status (4 Dec 2026)

| Segment | Evidence available | Missing |
|---|---|---|
| GriffinAI, The Sandbox data | Public explorer data (cite the links) | Explorer links are not yet collected in `docs/` |
| Scenario (b) drill | G1 (basic loop, 26 Nov and 2 Dec), G2 both ways (2 Dec), `AlarmReactive` S1 and S2 on testnet (2 Dec) with the stand-in `AlarmProbe` | Full loop with the real `AlarmExecutor` and a USDC exit. `docs/tx-hashes.md` has no data |
| Scenario (a) drill | G2 both ways, G6 pool and swap (2 Dec) | Full loop. Yala not verified, so keep "plausible variant" |
| Latency | Nothing yet | G5 has no data. `docs/latency-report.md` does not exist |
| False alarm and re-entry | Not built | The buy-back and re-enter flow |

## Segments

| Time | Segment | On screen | Claim limit |
|---|---|---|---|
| 0:00-0:20 | Hook and one-liner | One-liner: "When a token's bridge config is hijacked, your tokens exit to stablecoin automatically: no bot, no server, no issuer permission." | No claim beyond the one-liner |
| 0:20-0:50 | Two real incidents | GriffinAI: `setPeer` then fake mint, 1,344 s on BSC. The Sandbox: `DelegateSet` then fake mint, 24 s on Base, no `setPeer`. Block explorer links | Only these two are claimed as covered. Do not quote SAND minted amounts. Other incidents are not shown as protected |
| 0:50-1:30 | Scenario (b) drill | Holder registers, team swaps the peer, reactive tx, callback, USDC arrives in the holder wallet. Unregistered comparison wallet next to it | Label: "Drill on testnet, played by the team". Show only what the loop really does on testnet |
| 1:30-2:05 | Scenario (a) drill | Peer swapped on chain X, fake tokens bridged to Base, exit on Base | Only if the full loop is in `docs/tx-hashes.md`. Say the bridging step is the team's choice, since testnet has no natural arbitrage. Call it a "plausible variant" unless Yala is verified |
| 2:05-2:40 | Honest limits | Ordering B shown even if not caught. False alarm and one-click re-entry. Latency table (p50, p95, n) | Latency only from our own timestamped runs (G5). Without G5 data, drop the table and say so |
| 2:40-2:55 | Close | Repo link, contract addresses, "judges can run the drill themselves" | Say self-serve drill only if M13 shipped |

## Open items

- Language, voice-over, who speaks, recording and editing tools, video hosting: team decision (see `CONTEXT.md` gaps).
- Segment 2:05-2:40 waits for G5. Segment 1:30-2:05 waits for the full loop and the Yala check.
- Yala: use only the facts in Yala's official X post (https://x.com/yalaorg/status/1990433626136404267). Do not show the 120M or 7.7M figures. See `docs/claim-review.md` row Y1.
- Drill (delegate) shows only the signal, not The Sandbox `approveAndCall` bug (`PRD.md` §7.6).
- Do not claim personal use of OFT tokens (`PRD.md` §4.4).
