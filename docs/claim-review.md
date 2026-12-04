# Claim review checklist

Status: DRAFT. Owner: Raka. Source: `PRD.md` §2.2, §2.3, §4.4, §7.6, §13 and `CLAUDE.md` §2.2.

Use this list on the README, the video script, the DoraHacks BUIDL page, and the dashboard copy. Record each finding
in the ledger at the bottom. A finding is closed only when the fix is in the file and the source is cited.

## Allowed claims

| Claim | Condition |
|---|---|
| Protection for peer change (GriffinAI pattern) and delegate change (The Sandbox pattern) | Only after the drill is proven on-chain with tx hashes. Not yet: `docs/tx-hashes.md` has no data |
| GriffinAI timeline: `setPeer` to first fake mint 1,344 s | [Fact: BSC on-chain data] |
| The Sandbox timeline: `DelegateSet` to first fake mint 24 s, no `setPeer` | [Fact: Base on-chain data] |
| Only visible entry reacting to bridge-trust hijacks of OFT tokens | Say "as far as we can see". The gallery check is limited (`PRD.md` §4.5) |
| Gate results G1, G2, G6 passed on testnet | Cite `docs/gates.md` and its tx hashes |

## Not allowed

| Item | Reason |
|---|---|
| SAND minted-amount figures | Sources conflict (`PRD.md` §2.2) |
| Protection claims for StakeDAO, Yala, KelpDAO | Context only (`PRD.md` §2.3) |
| Any latency number not from our timestamped run | `PRD.md` §14, §19. G5 has no data yet |
| Personal use of OFT tokens by the team | None of us holds OFT tokens (`PRD.md` §4.4) |
| "Protects against The Sandbox bug" | The drill replays the signal, not `approveAndCall` (`PRD.md` §7.6) |
| Real incident wording for scenario (a) | Only after Yala is verified. Else "plausible variant". See ledger row Y1 |
| Business model as a claim | Issuer sales is future direction only (`PRD.md` §13) |
| Mock or placeholder data presented as real | `CLAUDE.md` §2.3 |
| A feature as working when it is not | `CLAUDE.md` §2.3. Applies to the landing page copy |

## Required statements

- Drills are real testnet transactions, played by the team or the judge.
- In drill (a), bridging fake tokens to Base is the team's choice. Testnet has no natural arbitrage.
- Ordering B is shown even when it is not caught.
- Drill token and pool are created by the team on testnet. The pool is not a market.

## Ledger

Verdict: **OK** (claim stands as written), **FIX** (change the copy), **CUT** (remove), **OPEN** (needs a source or a decision).

| # | Material | Claim | Source label | Status | Fix |
|---|---|---|---|---|---|
| L1 | Landing, Register | "Connect your wallet on Base Sepolia." Wallet flow and Register screen are not built (`LINKS.register` is `null`) | none | FIX | Rephrase as planned: "Planned: connect your wallet..." or hide the section until the screen exists |
| L2 | Landing, Register | "The dashboard reads its bridge config and warns you if a single verifier (DVN 1-of-1) secures it." Not built | none | FIX | Same as L1. The DVN check is in `PRD.md` §9 (M10) and is not verified |
| L3 | Landing, Register | "Sell portion (default 100%), slippage (default 20%)..." Defaults not verified against `AlarmExecutor` | `PRD.md` §9 | OPEN | Razaqi to confirm defaults (issue #34). Keep the copy as planned until confirmed |
| L4 | Landing, FAQ | "You give the executor an allowance, it never takes more than your balance or that allowance, and the USDC goes only to your own address." This matches executor invariants 1 and 3, which have Foundry tests (`AlarmExecutor.invariant.t.sol`) | `PRD.md` §8.2; `contracts/test` | OK for the contract. The dashboard that asks for the allowance is not built |
| L5 | Landing, FAQ | "A setPeer that does not change the value is ignored." `PeerSet` is emitted on every `setPeer` (`CLAUDE.md` §5). The reactive side must compare with the baseline. Not the same as "ignored" | `CLAUDE.md` §5 | FIX | Use: "A setPeer that does not change the value does not count as an alarm." Check against `AlarmReactive` before publishing |
| L6 | Landing, FAQ | "...you hold USDC and can buy back in one click from the dashboard, signed by you." Buy back is not built | none | FIX | Planned wording. Re-enter button copy is in `docs/ui-copy.md` |
| L7 | Landing, FAQ | Exit ladder: "100% at 20% slippage, then 50%, then the rest at 50%." Matches the rules recorded in commit `ba07171` | `docs/` exit ladder record | OK if unchanged. Re-check after any executor change |
| L8 | Landing, FAQ | "You choose at registration whether to stop, follow this ladder, or sell at any price." Registration option not built | none | FIX | Planned wording |
| L9 | Landing, threat section | GriffinAI and The Sandbox timelines (1,344 s and 24 s) | `PRD.md` §2.3, BSC and Base data | OK, cite the explorer link in the page |
| L10 | Landing, footer, drill CTA | "Not live yet" on launch, register, drill, buy back | `app/src/lib/links.ts` | OK. Keep the disabled state |
| Y1 | Video, PRD §2.2 | Yala: "120M YU minted on Polygon, bridged to Ethereum and Solana, sold for 7.7M USDC" | [Team claim] | OPEN. Yala's own post-mortem says 7.64M USDC stolen. Mint figures conflict: 30M (Yala, monthly update) vs 120M (third-party, Lookonchain). Yala says the cause was a leaked temporary deployment key, not a peer change. Yala's blog post-mortem could not be read on 4 Dec (HTTP 522). Keep scenario (a) as "plausible variant" until the post-mortem is read and tx hashes are cited |
| Y2 | PRD §2.2 and §18 #9 | PRD states the Yala figures as fact | [Team claim] | OPEN. Team decision: correct PRD §2.2 in a PR (`CLAUDE.md` §9) |
| D1 | Drill guide | "Chain X is Ethereum Sepolia (SIFI track)" | `CONTEXT.md` (25 Nov decision) | OK |
| D2 | Drill guide | Faucet amounts | Third-party sources conflict | FIX (done): no amounts listed, link to Base docs |
