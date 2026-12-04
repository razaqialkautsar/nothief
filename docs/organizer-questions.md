# Questions for the Reactive Omni Buildathon organizers

Status: DRAFT, not sent. Source: `PRD.md` §18 item 1. Sender: Raka. Channel and deadline: to be confirmed by the team.

Status update (25 Nov): item 1 is answered. DevRel confirmed on 23 Nov that ESC is for Unichain and Base only, so the team submits to SIFI with Ethereum Sepolia as chain X. Re-check items 2 to 6 before sending. Source: team update, `PRD.md` §4.4.

Evidence labels follow `PRD.md` §0.1.

## Message (BLUF)

Subject: nothief (4-person team): 6 rule questions before we submit on 4 Dec

Hello,

We are building nothief for the Reactive Omni Buildathon. It runs on Reactive Lasna and Base Sepolia, plus one more
testnet chain. We need six answers to avoid a rule mistake at submission. One question per point:

1. **Second chain and track.** The Every Second Counts brief names Unichain Sepolia and Base Sepolia. LayerZero lists
   Unichain Sepolia as deprecated, so we may need Ethereum Sepolia as our second chain. If we use Ethereum Sepolia, can
   we still enter Every Second Counts, or should we enter Set It and Forget It?
2. **Own liquidity pool.** The token in our demo is our own test token, so we create and seed the DEX pool ourselves on
   Base Sepolia. Is a team-created pool acceptable for the demo?
3. **Track choice.** Can we choose the track at submission time, after we measure our own latency?
4. **Team size.** Our team has 4 members. Is that within the limit?
5. **Judging window.** When does judging start and end? Our contracts must stay funded until it ends.
6. **Deadline.** What is the exact deadline time and time zone? We plan to submit on 4 Dec.

Thank you.
nothief team

## Why each question matters (internal)

| # | Question | Default if no answer | Source |
|---|---|---|---|
| 1 | Chain X and track | Submit to SIFI if chain X is Ethereum Sepolia | `PRD.md` §4.4, §17 |
| 2 | Self-seeded pool | Create our own pool | `PRD.md` §8.5 |
| 3 | Track at submission | Choose after G5 | `PRD.md` §4.4 |
| 4 | Team size | 4 members | `PRD.md` header |
| 5 | Judging window | Keep contracts funded for days after submission | `PRD.md` §17 |
| 6 | Deadline time zone | Submit on 4 Dec | `PRD.md` §4.1 |

Unichain Sepolia status: [Fact: LayerZero `/v1/metadata/deployments`, checked 19-20 Nov, per `PRD.md` §7.1].
The ESC brief wording: [Fact: DoraHacks Tracks tab, 18 Nov, per `PRD.md` §4.3].

## Re-check (4 Dec 2026)

Items 2 to 6 were re-read on 4 Dec. None of them has an answer in the repo or in the team notes, so they stay open.
Do not send until the team agrees on the channel, and check the official Reactive Omni rules first. The repo does not
hold the rules themselves.
