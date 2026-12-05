# CONTEXT.md: Current status and next steps

Last updated: 5 Dec 2026 (Razaqi). Update this file whenever the status changes (gates passed, contracts deployed,
decisions changed).

Read `PRD.md` and `CLAUDE.md` before this file.

---

## 1. Where the project stands

- **Deadline:** the event ends **5 Dec 2026** (time zone not published). The plan was to submit on 4 Dec. Whether the
  DoraHacks submission has been sent is not recorded here: confirm with the team.
- **Track: SIFI (Set It and Forget It)**, decided by Razaqi on 25 Nov. Chain X is Ethereum Sepolia. Organizers
  confirmed that testing on Lasna is enough (no mainnet). [Fact: Reactive DevRel, Telegram, 23 Nov]
- **Smart contracts are complete for the MVP and frozen.** `AlarmReactive` (#27), `AlarmExecutor` (#32, #33 fix for
  half-sold SecondCap holders), `BaselineReporter`, `DemoOFT`, `AttackerPeer`, `ExitMath`. Unit, fuzz, invariant,
  integration (both contracts as one loop) and fork tests pass in CI. Do not change contract code before the deadline:
  any change means a redeploy of both contracts and new evidence.
- **Deployed for the end-to-end drill (by Aga, 3 Dec):** `AlarmReactive` on Lasna
  `0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9` and `AlarmExecutor` on Base Sepolia
  `0xb8D1086b581d118981e25A6AeA2d98542f3B23fE`, both a Sourcify exact match. The Lasna address equals `AttackerPeer` on
  Ethereum Sepolia (same deployer and nonce); always name the chain. All addresses in `deployments/`.
- **Evidence on-chain:** scenario (b) with S2, full loop with real swaps to USDC (Run 3, 5 Dec, PR #45); delegate
  drill with two holders, a minOut enforced on-chain and an unregistered comparison wallet (Run 4, 5 Dec, PR #48).
  Not yet shown with the real executor: scenario (a); a false alarm with re-entry (`PRD.md` M12 3d: a legitimate
  change sells a holder, who then buys back); and the same-value ignore on-chain. Run 4's restore raised an alarm that
  sold nothing. Batching across callbacks and ordering B are listed as untested limitations in the README.
- **M13 (self-serve judge drill, `DrillFactory`) is cut** (Razaqi, 5 Dec; first item of the `PRD.md` §16 cut order).
  `docs/drill-guide.md` §2 has the manual path with the existing scripts.
- **App:** landing page (#44), dashboard screens (#40), Drill screen readiness checks (#41, #43), mobile nav (#42).
  The dashboard's fund-moving flows (approve, register, report, re-enter) are not yet reviewed by Razaqi and not yet
  tested on testnet.
- **Design:** final in `PRD.md`. Reasoning (Indonesian) in `D:\Project\HACKATHON LAGI\alarm-token-final.md`.

### Code in `main`

| Area | What exists | PR |
|---|---|---|
| Setup | Foundry project, pinned dependencies, solc 0.8.30 / `prague`, CI (`forge fmt --check`, `forge build`, `forge test`) | #2 |
| Drill contracts | `DemoOFT` (standard LayerZero V2 OFT), `AttackerPeer` (drill only) | #2, #17 |
| `BaselineReporter` | Chain-X baseline event, endpoint fixed at deploy | #12, #16 |
| `ExitMath` | `exitAmount`, `minOut`, `effectivePrice`, `priceFromSqrtPriceX96` | #15, #24 |
| `AlarmReactive` | S1 (peer), delegate, S2, baselines, reference price, keeperless `Progress` loop, `resetRun` | #27, #31 |
| `AlarmExecutor` | Registration, batched exit ladder, five invariants, deferral of SecondCap holders, `coverDebt` | #32, #33 |
| Loop test | Both contracts in one EVM with a relay that plays Reactive Network (7 scenarios) | #33 |
| Gate contracts | `G1Reactive`, `G1Receiver`, `AlarmProbe` (gate only, not part of the drill) | #19, #31 |
| Scripts | Deploy, wire, send, pool, swap, attacker, fake mint (forge); `wallet.sh`, `latency.sh`, `count-delegateset.sh`, `check-tx.sh` | #7, #10, #11, #14, #21, #29, #30, #37 |
| App | Landing page, dashboard screens, Drill screen | #20, #22, #40–#44 |
| Docs | `docs/gates.md`, `docs/tx-hashes.md`, `docs/drill-guide.md`, judge-facing drafts and claim ledger | #38, #39 |

## 2. Already verified (do not redo, but re-check on our own deployments)

| Item | Result | Source |
|---|---|---|
| `PeerSet` topic0 | `0x238399d4…b98b`, EID and peer in `data` | GAIN mainnet logs, `cast keccak` |
| `DelegateSet` | `DelegateSet(address sender, address delegate)`, no indexed params, emitted by EndpointV2 | LayerZero V2 source |
| `OFTReceived` | Emitted on every inbound OFT message, carries `srcEid` | LayerZero V2 source, Sandbox logs |
| `endpoint.delegates(oapp)`, `peers(eid)` | Both public getters | LayerZero V2 source |
| DVN config read | `getReceiveLibrary` then `getUlnConfig` | LayerZero V2 source (call not yet tested) |
| GriffinAI timeline | `setPeer` → fake mint: 1,344 s | BSC on-chain data |
| The Sandbox timeline | `DelegateSet` → first fake mint: 24 s, no `setPeer` | Base mainnet on-chain data |
| LayerZero EndpointV2 | Base and Ethereum Sepolia `0x6EDC…f10f`; Unichain Sepolia `0xb881…5035` (DEPRECATED) | Metadata + `eid()` on-chain, 25 Nov (`PRD.md` §7.1) |
| Uniswap v3 on Base Sepolia | Factory, NonfungiblePositionManager, SwapRouter02 verified on-chain | Uniswap docs + RPC, 25 Nov |
| USDC on Base Sepolia | `0x036CbD53842c5426634e7929541eC2318f3dCF7e`, `symbol()` = USDC, 6 decimals | Circle docs + RPC |
| Lasna EVM | PUSH0, TSTORE/TLOAD, MCOPY work. No blob support: `BLOBBASEFEE` crashes the RPC | `eth_call` probes, 23 Nov |
| Reactive API | Use Omni API from `reactive-lib-omni`. The official demo repo is Legacy | Reactive docs and repos |
| Reactive loop | `Ping` on Base Sepolia → `react()` on Lasna → callback on Base, and 3 rounds driven only by `Progress` | G1 run 2, 26 Nov (`docs/gates.md`) |
| Callback gas limit | The requested limit is the gas limit of the whole proxy tx: 200,000 left the callback 24,190 gas (~176,000 overhead). Whether the overhead is fixed is not measured | G1 run 1 trace, 26 Nov |
| Failed callbacks | Still charged: the proxy emits `CallbackFailure` and calls `pay()`. About 0.0000007 ETH per small callback on Base Sepolia | G1 run 1 and 2, 26 Nov |
| `getCallbacks(txHash)` | Returned `[]` even after the callback was delivered. Use the receiver's events and `CallbackRequested` (origin tx hash) instead | G1 run 1, 26 Nov |
| Ethereum Sepolia gas | New state costs much more than forge's `prague` simulation: `DemoOFT` creation ~19.9M gas (Base Sepolia ~2.9M), one new storage slot ~140k (Base ~56k). Broadcast with `--skip-simulation` | Failed and successful `BaselineReporter` deploys (`docs/gates.md` G1 finding 5); `cast estimate`, 27 Nov (README "Ethereum Sepolia gas") |
| Full loop with the real executor | Hijack on Base → `onAlarm` swaps to USDC into the holder's wallet in **2 s**; fake mint lands → `onConfirm` sells the rest in **1 s** (Base block timestamps, n = 1 each). Executor keeps 0 DEMO and 0 USDC | Run 3, 5 Dec (`docs/gates.md`, PR #45) |
| Delegate drill with the real executor | `setDelegate` on Base → `onAlarm` sells two holders in one callback in **2 s**; one holder's minOut 9,253 USDC units enforced on-chain; an unregistered wallet untouched; restoring the delegate sold nothing | Run 4, 5 Dec (`docs/tx-hashes.md`, PR #48) |
| Deployed bytecode = `main` | `AlarmReactive` (Lasna) and `AlarmExecutor` (Base Sepolia) are a Sourcify exact match for `e25abd4`. No contract source changed on `main` since | Sourcify, 4 Dec; `git diff e25abd4 main -- contracts`, 5 Dec |
| Restore is an alarm | Setting the old peer back raised `Alarm` and re-armed S2 | Run 3, 5 Dec |
| S2 is one-shot | The next `OFTReceived` from the watched EID disarms S2 and starts one confirm phase; `resetRun` does not disarm it | `AlarmReactive._onOftReceived`; `s2Watch` read on Lasna, 5 Dec |
| Chain clocks | A Lasna reactive tx can carry a block timestamp ~1 s before its origin tx on Base or Ethereum Sepolia. Measure latency between Base timestamps only | Run 3, 5 Dec |

Ethereum Sepolia's current fork activated on 6 Oct 2026 (`eth_config`), and its system contracts include builder
deposit and exit contracts. This suggests Glamsterdam with repriced state creation [Inference, not verified].

Fork rehearsal (not evidence): a Uniswap v3 DemoOFT/USDC pool on a Base Sepolia fork emitted `Swap` with two indexed
params (sender, recipient).

## 3. Not known yet (must be resolved by doing, not guessing)

- Price protection on-chain: Run 4 enforced a slippage minOut. The ladder fallback (half, then the rest) and the
  stale-price floor ran only in unit, fork and integration tests.
- Batch size on-chain: Run 4 sold two holders in one callback (347,248 gas). Fork estimate: about 4 holders per callback at the
  1,000,000 limit.
- Scenario (a) with the real executor.
- Latency with p50 and p95: only n = 1 per step so far.
- Whether the default `lzReceive` gas (200,000) is enough toward Ethereum Sepolia (G2 used 400,000 there).

## 4. Next steps

| # | Task | Owner | Status | Done when |
|---|---|---|---|---|
| 1 | Merge in order #45 → #48 → #46 → #47 | Razaqi | Aga approved #45, #47, #48 | All four merged |
| 2 | Run 4 (delegate drill) section in `docs/gates.md` | Razaqi, from Aga's 19-tx table | Done in `docs/tx-hashes.md` (#48) | Section in `docs/gates.md` |
| 3 | Top up for the judging window | Aga | Done: `AlarmReactive` about 4.99 lREACT (1.59 balance + 3.4 system-contract reserves via `depositTo`, debt 0; the Drill screen shows only the balance). `AlarmExecutor` not topped up, 0.00099 ETH | Balances read on-chain |
| 4 | Scenario (a): needs an `AttackerPeer` on **Base** | Aga | Not started | Full loop hashes recorded |
| 5 | False alarm with re-entry (M12 3d) and the same-value ignore on-chain. Ordering B is a documented limitation, not tested before submission | Aga | Not started | Hashes recorded |
| 6 | Latency rows for Run 3 (S1 2 s, S2 1 s) | Bayu | Open (#45 merged) | In the latency doc and dashboard |
| 7 | Dashboard fixes from the fund-moving review (Aga and Razaqi, 5 Dec): approve a small amount or warn instead of the whole balance by default; add a re-arm (`updateSettings`) action on My protection. Also stale screens: last drill alarm, latency, Activity banner, slippage default copy | Bayu | Open | Fix merged and deployed |
| 8 | Test the dashboard write flows on testnet | Bayu with the team | Not started | Tx hashes from the dashboard |
| 9 | Write Aga's `AlarmReactive` choices (§5) into `PRD.md` §7.4, §8 and §18 | Aga, Razaqi agrees | Open | `PRD.md` matches the code |

## 5. Open decisions and notes

Decided since the last update:
- Exit ladder and zero floor (Razaqi, 3 Dec): written in `PRD.md` §7.5 F3 step 4 and implemented.
- M13 cut (Razaqi, 5 Dec): `PRD.md` §6.1, §19.
- Approval policy (B5) in practice: the allowance is the user's choice and caps what can be sold (README, "Known
  limitations"). `PRD.md` §18 item 2 still lists the old default.

`AlarmReactive` choices by Aga, merged in #27 and running on testnet, **not yet written into `PRD.md`**:
- **S2 is one-shot:** it unsubscribes after the first matching `OFTReceived`, not on `ExitCompleted` (`PRD.md` §18
  item 6 still says `ExitCompleted`). Consequence seen in Run 3: a restore re-arms S2, and the next inbound transfer
  starts a confirm phase.
- **`Swap` subscription** per token at its first `Registered`, pool taken from that event.
- **Chain-X token** derived from `peerBase` read on-chain, not from user input.
- **`Progress` and `ExitCompleted` carry a phase** (1 = alarm, 2 = confirm).
- **`Registered` layout** `(user, baseToken, eidBase, eidX, pool, peerBase, delegateBase)`; the first registration of
  a token fixes its pair.
- **One exit run per token**; a confirmation during the alarm phase waits.
- **`reason`** encodes the origin chain: 1 peer on Base, 2 peer on X, 3 delegate on Base, 4 delegate on X. Only peer
  alarms arm S2.
- **Callback gas limit** 1,000,000, owner-settable. **`resetRun`**, owner only, clears a stuck run (it keeps baselines
  and the S2 watch).

Known limitations (README, "Known limitations"): first registration fixes the pool, first baseline trusted, 1-wei
registrations, non-refundable deposit, swaps cost lREACT, restore is an alarm, S2 stays armed after a peer alarm.

Repo hygiene:
- Branch protection on `main` is **not enabled** (GitHub API, 5 Dec). Most PRs since #23 were merged without a
  recorded GitHub review; #32 and #33 were reviewed. Razaqi.
- Repo description and topics on GitHub are empty. Raka (wording), Razaqi applies.
- The fork tests are skipped in CI (no RPC URL); run them locally with `BASE_SEPOLIA_RPC_URL`.
