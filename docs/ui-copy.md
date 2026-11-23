# Dashboard UI copy

Status: DRAFT for Bayu. Owner: Raka. Source: `PRD.md` §9, §3.1, §6.1. All strings are English.

Rules: empty states say "no data yet". No placeholder numbers. Every number links to its tx or contract read. Strings
marked WAIT depend on an open decision.

## Empty states

| Screen | Copy |
|---|---|
| My protection | "No data yet. You have not registered a token." |
| Activity | "No data yet. No alarms or exits have been recorded." |
| Latency | "No data yet. Latency appears after the first alarm." |
| Health | "No data yet. Connect to Base Sepolia to read contract balances." |

## Register

| Element | Copy |
|---|---|
| Portion under 100% warning | "The remainder is sold automatically only if a mass mint is confirmed (S2)." (from `PRD.md` §9) |
| DVN 1-of-1 warning (M10) | "This token uses a single verifier (1-of-1 DVN). A single compromised verifier can approve fake messages." WAIT: confirm wording with Razaqi |
| Approval line | WAIT: `PRD.md` §18 item 2 (approval policy). Default: "Approve the balance you hold now." |
| Protection deposit | "This deposit pays for the callback gas used when an alarm runs." WAIT: payment mechanics are verified at G4 |

## Status labels

| State | Copy |
|---|---|
| Protected | "X of Y tokens protected" (numbers from balance and allowance reads) |
| New EID seen | "Expansion?" label, as in `PRD.md` §9 |
| Debt in a contract | "Out of funds. Alarms will not run until this is covered." |

## Drill and re-entry

| Element | Copy |
|---|---|
| Drill badge | "DRILL: real testnet transactions, played by the team" |
| Judge drill (M13) | "DRILL: you control the demo token on testnet." |
| False alarm | "This looks like a false alarm. You can buy back in." |
| Re-enter button | "Re-enter: swap USDC back to the token" |

## Open items

- WAIT items need decisions from `PRD.md` §18 (items 2 and 5) and G4.
- Final brand names and colors: `docs/branding.md`.
