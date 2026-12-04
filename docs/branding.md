# Branding draft and brand kit

Status: DRAFT. Owner: Raka. Handoff target: Bayu (dashboard). Source: `PRD.md` §15, §9, and the colours and fonts in
`app/src/app/globals.css` (the live landing page).

The name nothief is final (team, 25 Nov).

## Positioning

- One-liner (official, `PRD.md` §1): "When a token's bridge config is hijacked, your tokens exit to stablecoin
  automatically: no bot, no server, no issuer permission."
- Metaphor for non-experts (`PRD.md` §2.1): a voucher printed only on a letter from a registered partner office. A
  thief swaps the partner, and the vouchers lose value. nothief sells your vouchers for stable money first.
- Differentiator: the only visible entry that reacts to bridge-trust hijacks of omnichain tokens, with on-chain
  evidence from two incidents (`PRD.md` §4.5; gallery check is limited).
- Tone: calm, factual, no hype. Drills are always labeled as drills.

## Brand kit (from the built landing page)

The landing page is the reference. Bayu builds the dashboard from these tokens.

| Token | Hex | Role |
|---|---|---|
| `ink` | `#000000` | Dark sections, text on light sections |
| `paper` | `#FFFFFF` | Light sections, text on dark sections, 1 px lines |
| `alarm` | `#EA7600` | Primary action, alarm, progress, active marker |

- Typeface: Poppins for everything (weights 400 to 700). Headings use weight 700 with letter-spacing -0.02em.
- Chain brand colours (Base, Ethereum, Reactive) are kept as brand colours on the landing, each with its source in code.
- Coolvetica is named for the hero tagline but is not bundled. The tagline falls back to Poppins until it is bundled
  (licence to check first).
- The hero wordmark "nothief" is an SVG image. The nav logo is Poppins text.

## Status colours (decided, 4 Dec 2026)

Use only the three tokens above. No green or red is added.

| State | Look | Contrast |
|---|---|---|
| Protected | Text in `ink` with the word "Protected" and a check mark. No fill colour | Pass |
| Attention | Marker in `alarm` (a bar or dot), text in `ink` | Pass (the marker is not text) |
| Alarm or failed | `alarm` fill with `ink` text | `ink` on `alarm` 7.09:1, pass |
| Drill | Text label "DRILL" with a thin outline. Never colour alone | Pass |

Rules: every state has a word, so colour is never the only signal. Do not put `alarm` text on `paper`: it is
2.96:1 and fails.

## Contrast (must fix before the dashboard ships)

- `paper` on Base blue `#0000FF`: 8.59:1 (pass). `paper/60` on Base blue: 3.42:1 (fail for small text).
- `paper` on Ethereum blue `#627EEA`: 3.69:1 (fail for normal text).
- `alarm` on `paper`: 2.96:1 (fail for large text, needs 3:1).

Fix options are in `app/` and owned by Bayu. Do not use these pairs for small text on the dashboard.

## Rules from the project

- No mock data in any brand asset that looks like real dashboard data (`CLAUDE.md` §2.3).
- Repo license is MIT. Use only assets and fonts that allow redistribution.

## Next steps

1. Team confirms the name (done, 25 Nov) and the status colour decision above.
2. Bayu fixes the contrast pairs or confirms the fix.
3. Make the logo and a thumbnail for the video and BUIDL page.
4. Send this file to Bayu.
