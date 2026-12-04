# Branding draft and brand kit

Status: DRAFT. Not final. Owner: Raka. Handoff target: Bayu (dashboard). Source: `PRD.md` §15, §9.

All items below are proposals [Opinion]. The team decides. The name nothief is final (team, 25 Nov).
Open: is the name final? (`.context` gap 2). Proposed lock date: 24 Nov, so the dashboard can use it from 25 Nov.

## Positioning

- One-liner (official, `PRD.md` §1): "When a token's bridge config is hijacked, your tokens exit to stablecoin
  automatically: no bot, no server, no issuer permission."
- Metaphor for non-experts (`PRD.md` §2.1): a voucher printed only on a letter from a registered partner office. A
  thief swaps the partner, and the vouchers lose value. nothief sells your vouchers for stable money first.
- Differentiator: the only visible entry that reacts to bridge-trust hijacks of omnichain tokens, with on-chain
  evidence from two incidents (`PRD.md` §4.5; gallery check is limited).
- Tone: calm, factual, no hype. Drills are always labeled as drills.

## Brand kit for Bayu (to fill after the team approves)

| Item | Proposal | Status |
|---|---|---|
| Logo | Alarm bell or signal mark, one color, works at 16 px and on dark backgrounds | Not made |
| Palette | Dark neutral background, one alert accent (amber), one safe accent (green), one danger color (red) | Hex values not chosen |
| Status colors | Protected = green, Attention = amber, Alarm or failed = red, Drill = distinct label color | Not chosen |
| Typography | One sans-serif for UI, one monospace for addresses and hashes. Free fonts only | Fonts not chosen |
| Drill label | Visible "DRILL (testnet, played by the team)" badge on every drill item | Copy in `docs/ui-copy.md` |

Rules from the project:
- No mock data in any brand asset that looks like real dashboard data (`CLAUDE.md` §2.3).
- Repo license is MIT. Use only assets and fonts that allow redistribution.

## Next steps

1. Team confirms the name.
2. Choose palette and fonts, record hex values here.
3. Make the logo and a thumbnail for the video and BUIDL page.
4. Send this file to Bayu.

## Decision needed: palette and font (conflict with the built landing page)

The landing page already in `app/` uses a different palette and font from the proposal above:

- Colours: black `#000000` (ink), white `#FFFFFF` (paper), orange `#EA7600` (alarm), defined in `app/src/app/globals.css`.
  The landing has no green, amber or red status colours.
- Font: Poppins (`next/font/google`). Coolvetica is referenced for the hero tagline but not bundled.

Team decision, one of:
1. Keep the landing palette and font. Then update the proposal table above to match, and Bayu builds the dashboard
   from the same tokens.
2. Keep the proposal (dark neutral, amber, green, red). Then the landing needs a rework before submission.

Until the team picks one, the dashboard must not invent a third set. Owner of the decision: the team, Raka prepares
the options.
