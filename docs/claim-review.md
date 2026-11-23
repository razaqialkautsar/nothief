# Claim review checklist

Status: DRAFT. Owner: Raka. Source: `PRD.md` §2.2, §2.3, §4.4, §7.6, §13 and `CLAUDE.md` §2.2.

Use this list on the README, the video script, the DoraHacks BUIDL page, and the dashboard copy. Record each finding
in the ledger at the bottom.

## Allowed claims

| Claim | Condition |
|---|---|
| Protection for peer change (GriffinAI pattern) and delegate change (The Sandbox pattern) | Only after the drill is proven on-chain with tx hashes |
| GriffinAI timeline: `setPeer` to first fake mint 1,344 s | [Fact: BSC on-chain data] |
| The Sandbox timeline: `DelegateSet` to first fake mint 24 s, no `setPeer` | [Fact: Base on-chain data] |
| Only visible entry reacting to bridge-trust hijacks of OFT tokens | Say "as far as we can see". The gallery check is limited (`PRD.md` §4.5) |

## Not allowed

| Item | Reason |
|---|---|
| SAND minted-amount figures | Sources conflict (`PRD.md` §2.2) |
| Protection claims for StakeDAO, Yala, KelpDAO | Context only (`PRD.md` §2.3) |
| Any latency number not from our timestamped run | `PRD.md` §14, §19 |
| Personal use of OFT tokens by the team | None of us holds OFT tokens (`PRD.md` §4.4) |
| "Protects against The Sandbox bug" | The drill replays the signal, not `approveAndCall` (`PRD.md` §7.6) |
| Real incident wording for scenario (a) | Only after Yala is verified. Else "plausible variant" |
| Business model as a claim | Issuer sales is future direction only (`PRD.md` §13) |
| Mock or placeholder data presented as real | `CLAUDE.md` §2.3 |

## Required statements

- Drills are real testnet transactions, played by the team or the judge.
- In drill (a), bridging fake tokens to Base is the team's choice. Testnet has no natural arbitrage.
- Ordering B is shown even when it is not caught.

## Ledger

| Material | Claim | Source label | Status | Fix |
|---|---|---|---|---|
| (no review done yet) | | | | |
