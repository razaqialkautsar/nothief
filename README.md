# nothief

**When a token's bridge is hijacked, holders exit to USDC automatically, into their own wallets.**

Cross-chain exit protection for holders of LayerZero V2 OFT tokens. Built for the Reactive Omni Buildathon,
track Set It and Forget It.

[Demo video (2:53)](https://youtu.be/kHmldwYL1vw) ·
[Live app](https://nothief.vercel.app) ·
[Every tx, with timestamps](docs/tx-hashes.md) ·
[Gate results](docs/gates.md) ·
[Spec](PRD.md)

## What it is

nothief watches the two settings an attacker changes to hijack a LayerZero bridge: the token's **peer** and its
**delegate**. A reactive contract on Reactive Network (Lasna testnet) sees the change. It triggers an executor on Base
Sepolia, which swaps each registered holder's tokens to USDC and sends the USDC to that holder's own wallet. There is no
bot, no server and no issuer permission. Tokens stay in the holder's wallet until an exit runs.

nothief does not stop the hijack, does not judge whether a change is legitimate, and does not hold anyone's tokens.

## Five minutes, if you are judging

1. **Watch the [demo video](https://youtu.be/kHmldwYL1vw)** (2:53). Both drills, with the explorer pages on screen.
2. **Open Drill 1 below**, then the [hijack tx](https://base-sepolia.blockscout.com/tx/0x04b98c2e02a1d9dabcf5a4e5707ef27d73025c63307ebf52e2145c08e154ef29)
   and the [callback tx 2 seconds later](https://base-sepolia.blockscout.com/tx/0x13ece33ae57fcaa9590e82f2096a1927624d1024c7a8758d187143a11c3548e6).
   The callback's token transfers show USDC going to the holder.
3. **Open the [reactive tx on Lasna](https://lasna.reactscan.net/tx/0xec644b0162db05a447c86dc59418f4760441dfb97dc2c450e7ec76a30d80e10f).**
   Its `CallbackRequested` event carries `originTxHash`: the hash of the hijack in step 2.
4. **Read the two callback entry points**,
   [`AlarmExecutor.onAlarm` and `onConfirm`](https://github.com/razaqialkautsar/nothief/blob/f6dc87ffc41a7ad9c043730eec077229305d1b18/contracts/src/executor/AlarmExecutor.sol#L324-L345),
   and the [swap whose `recipient` is always the holder](https://github.com/razaqialkautsar/nothief/blob/f6dc87ffc41a7ad9c043730eec077229305d1b18/contracts/src/executor/AlarmExecutor.sol#L360-L372).
5. **Read [what we have not run](#limits-and-roadmap).**

## The problem

- **Bridge hijacks are on-chain before the damage.** At GriffinAI (BSC, 24 Sep 2025) the bridge peer was changed with
  `setPeer`, and the first fake tokens were minted **1,344 s** later. At The Sandbox (Base, 21 Aug 2026) the LayerZero
  delegate was changed, and fake tokens followed **24 s** later. Block numbers and hashes: `PRD.md` §2.3.
- **Holders still react by hand.** Both warnings were public events. A holder had to see one, understand it, and sell
  before the fake supply reached the pool.
- **Issuers cannot be the fix.** In a hijack the issuer's own keys or config are the thing that changed.

## What it does

- **Watches peer and delegate on two chains.** `AlarmReactive` subscribes to `PeerSet` on each registered token and
  to `DelegateSet` on the LayerZero EndpointV2 of Base Sepolia and chain X (Ethereum Sepolia). Baselines are read
  on-chain, never typed in by a user.
- **Exits in two steps.** On the first alarm the executor sells the share each holder chose. If fake tokens then
  arrive (`OFTReceived` from the watched chain), a confirm callback sells the rest.
- **Price protection per holder.** A holder can set a minimum price. In Drill 2 that minimum was enforced on-chain
  (`minOut` 9,253 USDC units; the swap returned 9,684).
- **Leaves everyone else alone.** Only registered holders who approved the executor are sold. A wallet that never
  registered keeps its tokens.
- **Keeps running without us.** Batches continue through an on-chain `Progress` event, not a keeper. Scripts in
  `scripts/` are tooling only; the loop works if every script stops.

**What works today:** testnet only. Reactive Lasna (5318007), Base Sepolia (84532), Ethereum Sepolia (11155111).
Both drills below are real transactions, played by our team, including the attacker.

## Proof it works

### Contracts

Both sources are verified on Sourcify (exact match). All addresses are also in [`deployments/`](deployments/).

| Contract | Chain | Address |
|---|---|---|
| `AlarmReactive`: watches peers and delegates, requests callbacks | Reactive Lasna (5318007) | [`0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9`](https://lasna.reactscan.net/address/0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9) ([source](https://repo.sourcify.dev/5318007/0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9)) |
| `AlarmExecutor`: swaps registered holders' tokens to USDC, into their own wallets | Base Sepolia (84532) | [`0xb8D1086b581d118981e25A6AeA2d98542f3B23fE`](https://base-sepolia.blockscout.com/address/0xb8D1086b581d118981e25A6AeA2d98542f3B23fE) ([source](https://repo.sourcify.dev/84532/0xb8D1086b581d118981e25A6AeA2d98542f3B23fE)) |
| `DemoOFT`: drill token, a standard LayerZero V2 OFT | Base Sepolia and Ethereum Sepolia | [`0x8001E313bc10119856AbF33701574cd79800f810`](https://base-sepolia.blockscout.com/address/0x8001E313bc10119856AbF33701574cd79800f810) |
| DemoOFT/USDC pool, Uniswap v3, fee 0.3% | Base Sepolia | [`0x467FfbF78682C91289FF152Ff776e732b115b59B`](https://base-sepolia.blockscout.com/address/0x467FfbF78682C91289FF152Ff776e732b115b59B) |

The Lasna address of `AlarmReactive` is also the address of the drill-only `AttackerPeer` on Ethereum Sepolia (same
deployer and nonce). Always read it together with its chain.

### Drill 1: peer hijack on Base, the GriffinAI pattern (5 Dec 2026)

One holder with 100 DEMO, exit share 50%. Times are Base block timestamps, counted from the hijack.

| T | What it proves | Chain | Tx |
|---|---|---|---|
| 0 s | The attacker points the bridge peer at a fake contract (`PeerSet`) | Base Sepolia | [`0x04b98c2e…ef29`](https://base-sepolia.blockscout.com/tx/0x04b98c2e02a1d9dabcf5a4e5707ef27d73025c63307ebf52e2145c08e154ef29) |
| | Reactive Network raises the alarm; `originTxHash` is the hijack | Lasna | [`0xec644b01…e10f`](https://lasna.reactscan.net/tx/0xec644b0162db05a447c86dc59418f4760441dfb97dc2c450e7ec76a30d80e10f) |
| 2 s | Half the position (50 DEMO) is sold; 0.004864 USDC goes to the holder | Base Sepolia | [`0x13ece33a…48e6`](https://base-sepolia.blockscout.com/tx/0x13ece33ae57fcaa9590e82f2096a1927624d1024c7a8758d187143a11c3548e6) |
| 194 s | 500,000 fake DEMO arrive from Ethereum Sepolia (`OFTReceived`) | Base Sepolia | [`0x4475e1c1…9810`](https://base-sepolia.blockscout.com/tx/0x4475e1c15f4056fe89f832d7c870a0c64c149d46d45a7934fbe327c25aab9810) |
| | The fake mint confirms the attack; a second callback is requested | Lasna | [`0x9c54ddc7…a106`](https://lasna.reactscan.net/tx/0x9c54ddc70e8c2009117fac2ef3092c4c3ff4e01770c548f6b8ee1d6a8184a106) |
| 195 s | The other 50 DEMO are sold; 0.004859 USDC goes to the holder | Base Sepolia | [`0xb388e971…df55`](https://base-sepolia.blockscout.com/tx/0xb388e971617c90a106655abe81b6762d0454754f5c83779bc64f9ffeb18adf55) |

The first half was out 192 s before the fake mint landed. The fake mint was sent from Ethereum Sepolia in
[`0xb0cc468a…f65e`](https://eth-sepolia.blockscout.com/tx/0xb0cc468a5fc0147b3c3af97b11a2c209205c8b239845a80807de65fa4848f65e).
This holder used `AnyPrice`, so price protection was not exercised in this run.

### Drill 2: delegate change on Base, the signal seen at The Sandbox (5 Dec 2026)

Two registered holders, each with 100 DEMO, and one comparison wallet that never registered.

| T | What it proves | Chain | Tx |
|---|---|---|---|
| 0 s | The owner key sets a new LayerZero delegate (`DelegateSet` from EndpointV2) | Base Sepolia | [`0xa8605ac5…70e3`](https://base-sepolia.blockscout.com/tx/0xa8605ac56be4dddc6da8aa0c3595879b706f54226bc5430db579dae0a8bf70e3) |
| | Reactive Network raises the alarm | Lasna | [`0x2597a61e…776b`](https://lasna.reactscan.net/tx/0x2597a61e922fb9b8dc6774b441c69764c1a0f5a3d5866120879fa3e8e010776b) |
| 2 s | One callback sells both holders to USDC. Holder A: `minOut` 0, got 9,703 USDC units. Holder B: `minOut` 9,253 (its minimum price, enforced on-chain), got 9,684 | Base Sepolia | [`0x330f3952…574d`](https://base-sepolia.blockscout.com/tx/0x330f39524f867c59a0f7e22b28e7e7cda67489f2684f754ef5a8fe2dc798574d) |

The comparison wallet [`0xCF4D…7414`](https://base-sepolia.blockscout.com/address/0xCF4D42748AF8D06657F578597B080935191D7414)
still held 100 DEMO after the run (`balanceOf` read on 5 Dec, `docs/gates.md` Run 4). Only the delegate-change signal
is replayed; The Sandbox's contract bug is not.

### Check any of it yourself

```sh
bash scripts/check-tx.sh base  <origin or callback hash>
bash scripts/check-tx.sh lasna <reactive tx hash>
```

Full tables with gas, setup transactions and findings: [`docs/gates.md`](docs/gates.md) (Run 3 and Run 4) and
[`docs/tx-hashes.md`](docs/tx-hashes.md).

### Tests

`forge test`: 232 passed, 0 failed, 3 skipped (the skipped ones are fork tests that need `BASE_SEPOLIA_RPC_URL`).
Run on commit `f6dc87f`, 5 Dec 2026. CI runs `forge fmt --check`, `forge build` and `forge test` on every PR.

Four of the five executor invariants have Foundry invariant tests: proceeds go only to the seller, there is one token
path, it never takes more than `min(balance, allowance)`, and callbacks never revert. The fifth, callback access, has
fuzz tests (`testFuzz_onAlarm_onlyTheProxy`, `testFuzz_onAlarm_onlyTheReactiveSender`). An integration test runs both contracts in one EVM with a relay standing in for Reactive
Network (7 scenarios).

## Architecture and trust model

```mermaid
flowchart LR
    subgraph X["Chain X: Ethereum Sepolia"]
        TX["DemoOFT (chain X)"]
        BR["BaselineReporter"]
        EX["LayerZero EndpointV2"]
    end
    subgraph B["Base Sepolia"]
        TB["DemoOFT (Base)"]
        EB["LayerZero EndpointV2"]
        AE["AlarmExecutor"]
        P["Uniswap v3 pool DEMO/USDC"]
        H["Holder wallet"]
    end
    subgraph L["Reactive Lasna"]
        AR["AlarmReactive"]
    end
    TB -- "PeerSet, OFTReceived" --> AR
    EB -- "DelegateSet" --> AR
    TX -- "PeerSet" --> AR
    EX -- "DelegateSet" --> AR
    BR -- "Baseline" --> AR
    AE -- "Registered, Progress, ExitCompleted" --> AR
    AR -- "callback: onAlarm / onConfirm" --> AE
    AE -- "swap" --> P
    P -- "USDC" --> H
```

- **Holders keep custody.** Tokens stay in the holder's wallet. A holder approves the executor and registers. The
  allowance is the most that can ever be sold.
- **One way out.** The only path that moves a holder's tokens is a swap to USDC whose `recipient` is that holder.
  There is no withdraw function for holder tokens and no fee on exits.
- **No owner on the executor.** `AlarmExecutor` has no owner. Its callbacks accept only the Reactive callback proxy,
  and only with `AlarmReactive` as the reactive sender (`onlyServiceProvider` and `onlyCallbackSender`).
- **No issuer involvement.** Everything nothief reads is a public event or a public getter (`peers(eid)`,
  `endpoint.delegates(oapp)`).
- **What the team can do.** The `AlarmReactive` owner can set the executor once, change the callback gas limit,
  withdraw the contract's own lREACT, and clear a stuck exit run (`resetRun`). None of these move holder tokens, and
  `AlarmExecutor` has no owner at all.
- **Costs.** Callbacks are paid from holders' protection deposits in the executor. Any debt stops callbacks silently;
  anyone can top up and call `coverDebt()`.

## Sponsor technology

| Concern | Sponsor API or tool | File |
|---|---|---|
| Watch peer and delegate events on two chains, react without a server | Reactive Network Omni API: `AbstractReactive`, `SYSTEM.subscribe`, `react()` with `onlySystem` | [`contracts/src/reactive/AlarmReactive.sol`](contracts/src/reactive/AlarmReactive.sol) |
| Act on Base from Lasna | Reactive `SYSTEM.requestCallbackV_1_0`, callback proxy, `AbstractCallback` | [`AlarmReactive.sol`](contracts/src/reactive/AlarmReactive.sol), [`contracts/src/executor/AlarmExecutor.sol`](contracts/src/executor/AlarmExecutor.sol) |
| Bridge trust settings and drill token | LayerZero V2: `OFT`, `PeerSet`, EndpointV2 `DelegateSet`, `peers()`, `delegates()` | [`contracts/src/demo/DemoOFT.sol`](contracts/src/demo/DemoOFT.sol), [`contracts/src/reporter/BaselineReporter.sol`](contracts/src/reporter/BaselineReporter.sol) |
| Where the exit happens | Base Sepolia, Uniswap v3 `SwapRouter02` | [`AlarmExecutor.sol`](contracts/src/executor/AlarmExecutor.sol) |

## Judge's tour

Pinned to commit [`f6dc87f`](https://github.com/razaqialkautsar/nothief/tree/f6dc87ffc41a7ad9c043730eec077229305d1b18).

| What | Where | Why it matters |
|---|---|---|
| `react()` routes every log, never reverts to filter | [`AlarmReactive.sol` L294](https://github.com/razaqialkautsar/nothief/blob/f6dc87ffc41a7ad9c043730eec077229305d1b18/contracts/src/reactive/AlarmReactive.sol#L294) | Non-matching logs are ignored, so a stray event costs nothing extra |
| Topic count and data length checked before decoding | [`AlarmReactive.sol` L377-L400](https://github.com/razaqialkautsar/nothief/blob/f6dc87ffc41a7ad9c043730eec077229305d1b18/contracts/src/reactive/AlarmReactive.sol#L377-L400) | `DelegateSet` has no indexed fields; the sender is filtered inside `react()` |
| Callback request carrying `originTxHash` | [`AlarmReactive.sol` L548-L560](https://github.com/razaqialkautsar/nothief/blob/f6dc87ffc41a7ad9c043730eec077229305d1b18/contracts/src/reactive/AlarmReactive.sol#L548-L560) | Every exit can be traced back to the event that caused it |
| Callback entry points, double-gated | [`AlarmExecutor.sol` L324-L345](https://github.com/razaqialkautsar/nothief/blob/f6dc87ffc41a7ad9c043730eec077229305d1b18/contracts/src/executor/AlarmExecutor.sol#L324-L345) | Only the callback proxy, and only with our reactive contract as sender |
| Swap `recipient` is the holder | [`AlarmExecutor.sol` L360-L372](https://github.com/razaqialkautsar/nothief/blob/f6dc87ffc41a7ad9c043730eec077229305d1b18/contracts/src/executor/AlarmExecutor.sol#L360-L372) | Proceeds cannot go anywhere else |
| One holder's failure is caught | [`AlarmExecutor.sol` L496-L502](https://github.com/razaqialkautsar/nothief/blob/f6dc87ffc41a7ad9c043730eec077229305d1b18/contracts/src/executor/AlarmExecutor.sol#L496-L502) | A bad token or a failed swap does not stop the others |
| Executor invariants | [`AlarmExecutor.invariant.t.sol` L157-L178](https://github.com/razaqialkautsar/nothief/blob/f6dc87ffc41a7ad9c043730eec077229305d1b18/contracts/test/invariant/AlarmExecutor.invariant.t.sol#L157-L178) | The four fund-safety properties, fuzzed |
| Both contracts as one loop | [`AlarmLoop.t.sol` L310-L393](https://github.com/razaqialkautsar/nothief/blob/f6dc87ffc41a7ad9c043730eec077229305d1b18/contracts/test/integration/AlarmLoop.t.sol#L310-L393) | Peer hijack, delegate change, same-value `setPeer`, many holders, a second alarm mid-run |

## Run and test

Prerequisites: [Foundry](https://getfoundry.sh) v1.7.1 (the version CI uses), Node.js 24 with npm, and git.

```sh
git clone --recurse-submodules https://github.com/razaqialkautsar/nothief.git
cd nothief/contracts
npm ci          # required before forge build: LayerZero and OpenZeppelin sources come from npm
forge build
forge test
```

Deploy, wire, drill and gate commands are in [Developer reference](#developer-reference) below. To run the peer
hijack yourself on testnet, follow
[Drill: hijack a peer and fire a fake mint](#drill-hijack-a-peer-and-fire-a-fake-mint-testnet-drill-only).

## How it maps to the judging criteria

- **Execution.** Reactive txs and callbacks are on-chain for both drills, linked in [Proof it works](#proof-it-works).
  Contracts are verified on Sourcify.
- **Integration.** Reactive Network is the only thing that connects cause and action: the event happens on Base or
  Ethereum Sepolia, the decision runs on Lasna, the exit happens on Base. There is no server to fall back on.
  See [Sponsor technology](#sponsor-technology).
- **Usefulness.** The two patterns covered are taken from real incidents, GriffinAI and The Sandbox
  ([The problem](#the-problem)). A holder registers once and does nothing at alarm time.
- **Craft.** 232 tests including invariant and fuzz tests, an integration test of the full loop, CI on every PR, a
  dashboard at [nothief.vercel.app](https://nothief.vercel.app), and every number in this README tied to a tx.

## Limits and roadmap

Not run on testnet with the real executor yet:

- A hijack on chain X (the peer changed on Ethereum Sepolia). It is covered by the integration test only.
- The false-alarm flow: a legitimate change sells a holder, who then buys back and re-registers.
- Batching across several callbacks (covered by unit and fork tests only), and "ordering B", where the attacker
  prepares the fake message first and then changes the peer and executes it at once.

Known behavior, accepted for this hackathon:

- **Each timing is from one run (n = 1).** We publish no p50 or p95.
- **Restoring a peer or delegate is also an alarm.** After a drill, restore first, then re-arm.
- **The first baseline is trusted.** A token hijacked before anyone registers records the attacker's values.
- **The dashboard's approve and register flows** have not been tested on testnet or reviewed by our contract owner.
  The drills above used the scripts.
- A self-serve drill (a judge deploys their own token from the app) was cut. The drill commands are in the
  Developer reference.

Roadmap, each with the condition that marks it done:

- [ ] Scenario (a) on testnet: done when a `PeerSet` on Ethereum Sepolia produces an exit on Base, with tx hashes in
  `docs/tx-hashes.md`.
- [ ] False alarm and re-entry: done when a holder is sold by a legitimate change, re-registers, and is sold again by
  the next drill.
- [ ] Latency distribution: done when `scripts/latency.sh` has at least 20 runs and p50 and p95 are published.

## Team

| Member | Role |
|---|---|
| Razaqi | Smart contracts: `AlarmExecutor`, `DemoOFT`, `AttackerPeer`, `BaselineReporter`, tests |
| Aga | Backend: `AlarmReactive`, gate experiments, deploy scripts, drills, CI |
| Bayu | Frontend: dashboard |
| Raka | Branding, demo video, README, DoraHacks page |

## License

MIT, see [`LICENSE`](LICENSE). Third-party code keeps its own license; see [Licensing notes](#licensing-notes).

---

## Developer reference

### Repository layout

| Path | Content |
|---|---|
| `contracts/` | Foundry project (Solidity): reactive contract, executor, reporter, drill contracts |
| `app/` | Dashboard (Next.js). Frontend only, no backend |
| `scripts/` | Off-chain tooling: drill runner, latency tool, funding helpers. Not part of the protection loop |
| `deployments/` | Deployed addresses per chain |
| `docs/` | Gate results, tx-hash evidence, architecture, drill guide |
| `.github/workflows/ci.yml` | CI: `forge build` and `forge test` |
| `PRD.md` | Product and technical spec |
| `CLAUDE.md` | Working rules for the team and AI agents |
| `CONTEXT.md` | Current status and next steps |

### Build and test

Prerequisites: [Foundry](https://getfoundry.sh) v1.7.1 (the version CI uses), Node.js 24 with npm, and git.

```sh
git clone --recurse-submodules https://github.com/razaqialkautsar/nothief.git
cd nothief/contracts
npm ci          # REQUIRED before forge build: LayerZero and OpenZeppelin sources come from npm
forge build
forge test
```

If you cloned without `--recurse-submodules`, run `git submodule update --init --recursive` first.

`forge build` fails with missing `@layerzerolabs/...` or `@openzeppelin/...` imports if `npm ci` has not been run.

### Deploy `DemoOFT` (testnet drill token)

`contracts/script/DeployDemoOFT.s.sol` deploys one `DemoOFT` on the chain behind the RPC URL. It only accepts the
testnet chain IDs Base Sepolia (84532), Ethereum Sepolia (11155111), and Unichain Sepolia (1301), and it checks that the
LayerZero endpoint reports the expected EID before deploying. The deployer becomes owner and LayerZero delegate.

```sh
cd contracts
source ../.env   # PRIVATE_KEY must be a dedicated testnet-only key
# Dry run (no transaction is sent):
forge script script/DeployDemoOFT.s.sol --rpc-url $BASE_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY
# Send it, once per chain. Ethereum Sepolia needs --skip-simulation (see "Ethereum Sepolia gas" below):
forge script script/DeployDemoOFT.s.sol --rpc-url $BASE_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast
forge script script/DeployDemoOFT.s.sol --rpc-url $ETH_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast \
  --skip-simulation
```

**Ethereum Sepolia gas.** Ethereum Sepolia charges much more gas for new state than forge's local `prague` simulation
expects, so a broadcast with forge's own gas limit runs out of gas (two failed `BaselineReporter` deploys, `docs/gates.md`
G1 finding 5). Node estimates on 27 Nov 2026 (`cast estimate`):

| Action | Ethereum Sepolia | Base Sepolia |
|---|---|---|
| Create `DemoOFT` | 19,914,146 | 2,884,509 |
| Create `BaselineReporter` | 1,783,290 | 279,507 |
| USDC `approve` to a new spender (one new storage slot) | 139,993 | 56,216 |

- Add `--skip-simulation` to every `--broadcast` on Ethereum Sepolia (deploy, wire, send) so the node estimates the gas.
- The `DemoOFT` creation is above 16,777,216 gas. An `eth_call` with that limit runs out of gas; one with 20,000,000
  succeeds. The broadcast with the node's estimate is not tested yet.
- For sends toward Ethereum Sepolia, pass `LZ_RECEIVE_GAS=400000` as a precaution. The destination `lzReceive` writes
  new storage there, and the default 200,000 is not measured on Ethereum Sepolia.

Optional environment variables: `DEMO_OFT_NAME`, `DEMO_OFT_SYMBOL`, `DEMO_OFT_INITIAL_SUPPLY` (whole tokens, default
1,000,000). Record the printed address in `deployments/` and the tx hash in `docs/gates.md`.

Then wire the peers, once per chain, each time pointing at the token on the other chain
(`contracts/script/WireDemoOFT.s.sol`). The signer must own the local token. It skips the call if the peer is already
set, because `PeerSet` is emitted on every `setPeer`, even with an unchanged value.

```sh
# On Base Sepolia, pointing at the Ethereum Sepolia token (EID 40161). Swap the values for the other chain.
LOCAL_OFT=0x... REMOTE_EID=40161 REMOTE_OFT=0x... \
  forge script script/WireDemoOFT.s.sol --rpc-url $BASE_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast
# On Ethereum Sepolia, pointing at the Base Sepolia token (EID 40245):
LOCAL_OFT=0x... REMOTE_EID=40245 REMOTE_OFT=0x... \
  forge script script/WireDemoOFT.s.sol --rpc-url $ETH_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast \
  --skip-simulation
```

Then send tokens across (`contracts/script/SendDemoOFT.s.sol`), one direction per run. Run it again on the other chain
for the opposite direction (gate G2). The signer pays the LayerZero fee in native token and must hold the tokens. The
script prints the GUID; track it on LayerZero Scan (testnet) and record the source and destination tx hashes in
`docs/gates.md`. Optional: `TO` (recipient, default the signer), `LZ_RECEIVE_GAS` (default 200000).

```sh
# Base Sepolia -> Ethereum Sepolia
LOCAL_OFT=0x... DST_EID=40161 AMOUNT_TOKENS=100 LZ_RECEIVE_GAS=400000 \
  forge script script/SendDemoOFT.s.sol --rpc-url $BASE_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast
# Ethereum Sepolia -> Base Sepolia
LOCAL_OFT=0x... DST_EID=40245 AMOUNT_TOKENS=100 \
  forge script script/SendDemoOFT.s.sol --rpc-url $ETH_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast \
  --skip-simulation
```

### Drill: hijack a peer and fire a fake mint (testnet, drill only)

All roles are played by the team (or the judge). `AttackerPeer` is labeled drill-only in code. Scenario (b) shown; for
scenario (a) swap the chains.

```sh
cd contracts
# 1. Chain X: deploy the attacker (owner = signer). Ethereum Sepolia needs --skip-simulation.
forge script script/DeployAttackerPeer.s.sol --rpc-url $ETH_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast   --skip-simulation
# 2. Chain X: point the attacker at the victim token on Base (WireDemoOFT works for any OApp the signer owns).
LOCAL_OFT=<attacker> REMOTE_EID=40245 REMOTE_OFT=<DemoOFT on Base>   forge script script/WireDemoOFT.s.sol --rpc-url $ETH_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast   --skip-simulation
# 3. Base: the hijack. The token owner switches the peer for chain X to the attacker (emits PeerSet).
LOCAL_OFT=<DemoOFT on Base> REMOTE_EID=40161 REMOTE_OFT=<attacker>   forge script script/WireDemoOFT.s.sol --rpc-url $BASE_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast
# 4. Chain X: fire the fake mint toward Base (AMOUNT_TOKENS in whole tokens).
ATTACKER=<attacker> DST_EID=40245 AMOUNT_TOKENS=500000   forge script script/SendFakeMint.s.sol --rpc-url $ETH_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast   --skip-simulation
```

Restore the legitimate peer afterwards with step 3 using the real chain X token.

### G6 pool: DemoOFT/USDC on Uniswap v3 (Base Sepolia)

Two scripts create and test the pool for gate G6. Both accept Base Sepolia only. Uniswap v3 is the working choice; v4 was
not evaluated (`PRD.md` section 18, item 4 stays open until G6 is recorded on-chain).

1. Get testnet USDC at the Circle faucet for the deployer wallet.
2. `contracts/script/CreateDemoPool.s.sol` creates the pool and seeds full-range liquidity. The ratio of the two
   amounts sets the starting price. Required env: `DEMO_OFT`, `DEMO_TOKENS`, `USDC_TOKENS` (whole tokens). Optional:
   `POOL_FEE` (default 3000).
3. `contracts/script/SwapDemoPool.s.sol` sells DemoOFT for USDC. Use its tx hash to read the pool `Swap` event and note
   the format in `docs/gates.md`. Required env: `DEMO_OFT`, `SELL_TOKENS`.

```sh
cd contracts
DEMO_OFT=0x... DEMO_TOKENS=100000 USDC_TOKENS=10 \
  forge script script/CreateDemoPool.s.sol --rpc-url $BASE_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast
DEMO_OFT=0x... SELL_TOKENS=1000 \
  forge script script/SwapDemoPool.s.sol --rpc-url $BASE_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast
```

`test/fork/DemoPool.fork.t.sol` rehearses both scripts on a Base Sepolia fork. It runs only when `BASE_SEPOLIA_RPC_URL`
is set, so CI skips it. A fork run is a rehearsal, not evidence: gate results need real tx hashes.

### G1: basic Reactive loop (Lasna ↔ Base Sepolia)

Gate G1 (`PRD.md` section 14) uses two gate-only contracts in `contracts/src/gates/`. They are not part of the
protection loop.

- `G1Receiver` (Base Sepolia) emits `Ping`, `Progress`, and `Watch`, and receives the callbacks.
- `G1Reactive` (Lasna) reacts to those events and requests the callbacks:
  - `Ping(n)` → `onRound`. Each round emits `Progress` until `n` rounds are done, with no bot (G1 ii).
  - `Watch(token)` → `react()` subscribes to `Baseline` for that token on chain X (G1 i). The first `Baseline`
    is forwarded to Base through `onBaseline` (G1 iii), then the subscription is removed.

Deploy order follows the Reactive rule: reactive contract, then callback contract, then the setter.

```sh
cd contracts
source ../.env
# 1. Lasna: G1Reactive, funded with lREACT at deployment (amount in wei)
G1_FUND_WEI=... forge script script/DeployG1Reactive.s.sol --rpc-url $LASNA_RPC_URL --private-key $PRIVATE_KEY --broadcast
# 2. Base Sepolia: G1Receiver, bound to the callback proxy and G1Reactive, funded with ETH for callbacks
G1_REACTIVE=0x... G1_FUND_WEI=... \
  forge script script/DeployG1Receiver.s.sol --rpc-url $BASE_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast
# BaselineReporter on Ethereum Sepolia: --skip-simulation, because forge underestimates contract-creation gas there
forge script script/DeployBaselineReporter.s.sol --rpc-url $ETH_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY \
  --broadcast --skip-simulation
# 3. Lasna: configure (subscribes to the receiver's events). REPORTER = BaselineReporter on Ethereum Sepolia.
cast send $G1_REACTIVE "configure(uint256,address,uint256,address)" 84532 $G1_RECEIVER 11155111 $REPORTER \
  --rpc-url $LASNA_RPC_URL --private-key $PRIVATE_KEY
```

Run and check the loop:

```sh
# Basic loop + Progress continuation: 3 rounds
cast send $G1_RECEIVER "ping(uint256)" 3 --rpc-url $BASE_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY
cast call $G1_RECEIVER "roundsReceived()(uint256)" --rpc-url $BASE_SEPOLIA_RPC_URL   # expect 3
# Callbacks requested by one reactive tx. It returned [] in G1 even after delivery, so check the receiver's events
# and the proxy's CallbackFailure event as well
cast call 0x8888888888888888888888888888888888888888 \
  "getCallbacks(uint256)((uint256,address,uint256,uint256,uint256,bytes)[])" $REACTIVE_TX_HASH --rpc-url $LASNA_RPC_URL

# Dynamic subscription + Baseline: watch a chain-X token, then report it on Ethereum Sepolia
cast send $G1_RECEIVER "watch(address)" $TOKEN_X --rpc-url $BASE_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY
cast send $REPORTER "report(address,uint32)" $TOKEN_X 40245 --rpc-url $ETH_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY
cast call $G1_RECEIVER "baselines(address)(uint32,bytes32,address,bool)" $TOKEN_X --rpc-url $BASE_SEPOLIA_RPC_URL

# Health: any debt stops execution silently
cast call 0x8888888888888888888888888888888888888888 "debt(address)(uint256)" $G1_REACTIVE --rpc-url $LASNA_RPC_URL
cast call 0x476F44b11F5C942c58f4c8E3d0300E5710743585 "debt(address)(uint256)" $G1_RECEIVER --rpc-url $BASE_SEPOLIA_RPC_URL
```

The callback gas limit is the gas limit of the whole proxy tx; the callback itself gets much less (see
`docs/gates.md`, G1 findings). Change it with `setCallbackGasLimit(uint64)` on `G1Reactive`. After the experiment,
`withdraw(uint256)` on either contract returns unused funds to the owner.

Find the reactive tx for an origin tx on Reactscan (`https://lasna.reactscan.net`). Record every origin, reactive,
and callback tx hash in `docs/gates.md`.

G1 (iv), the `DelegateSet` rate on the testnet endpoints, is counted off-chain with `cast logs` (topic0
`0x6ee10e9e…3981`, emitter `0x6EDCE654…f10f`) over a fixed block range on each chain. No paid subscription is needed
for that count.

### `AlarmExecutor` (Base Sepolia)

`contracts/src/executor/AlarmExecutor.sol` sells registered holders' tokens to USDC when `AlarmReactive` calls
`onAlarm` (and the remainder on `onConfirm`). Proceeds go straight to each holder's wallet. It has no owner. The exit
ladder and price rules are in `PRD.md` §7.5 F3 and §8.2.

Deploy order: `AlarmReactive` on Lasna first (a fresh one: `setExecutor` works only once), then:

```sh
cd contracts
ALARM_REACTIVE=0x... ALARM_EXECUTOR_FUND_WEI=10000000000000000 \
  forge script script/DeployAlarmExecutor.s.sol --rpc-url $BASE_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast
# Then on Lasna: AlarmReactive.setExecutor(<AlarmExecutor address>), and fund both contracts.
```

A holder registers with an approval first. Prices use the `ExitMath` unit (USDC units per token unit × 1e36; the G6
pool's 0.0001 USDC per token is `1e20`):

```sh
cast send $DEMO_OFT "approve(address,uint256)" $ALARM_EXECUTOR $(cast max-uint) --rpc-url $BASE_SEPOLIA_RPC_URL \
  --private-key $PRIVATE_KEY
# register(baseToken, eidX, portionBps, slippageBps, mode (0 Stop, 1 SecondCap, 2 AnyPrice), floorPrice)
cast send $ALARM_EXECUTOR "register(address,uint32,uint16,uint16,uint8,uint256)" $DEMO_OFT 40161 10000 2000 1 \
  50000000000000000000 --value 0.001ether --rpc-url $BASE_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY
```

The fork test `test/fork/AlarmExecutor.fork.t.sol` runs a full exit through the real SwapRouter02 and the G6 pool:
`BASE_SEPOLIA_RPC_URL=https://sepolia.base.org forge test --match-contract AlarmExecutorForkTest -vv`.

**Known limitations of `AlarmExecutor`** (accepted for the hackathon):

- The first registration of a token fixes its pool and chain-X EID. The first baseline is trusted as it is: a token
  hijacked before anyone registers records the attacker's values.
- Anti-spam is only a non-zero balance and allowance. Many 1-wei registrations from different addresses push real
  holders into later batches (about 4 holders per callback at the default limit).
- Holders are processed in registration order, one phase at a time. After an exit a holder is `Done` (or
  `AlarmExited`) and must call `updateSettings` to be protected again, for example before the next drill.
- The protection deposit pays callback fees and is not refundable. If the contract runs out of ETH, the callback proxy
  records a debt and callbacks stop silently; anyone can top it up and call `coverDebt()`.
- Every swap in a tracked pool, including the exit swaps themselves, is one reactive tx for `AlarmReactive` and costs
  lREACT.
- Gas figures are from a Base Sepolia fork, not on-chain: one swap attempt (`executeSwap`) is about 164,000 gas cold
  and 115,000 warm against the 250,000 `SWAP_GAS` budget. Gate G4 measures them on testnet.
- The allowance is the most that can be sold: an exit takes at most `min(balance, allowance)` times the portion.
  Approve only the amount you want protected. The `approve` example above uses the maximum, which protects (and can
  sell) the whole balance.

**Known limitations of the loop** (`AlarmReactive`, seen on testnet in Run 3, `docs/gates.md`):

- Restoring a peer or delegate is an alarm too. At an alarm the baseline moves to the new value, so setting the old
  value back is another change. A holder who is armed at that moment is sold. After a drill, restore first, then
  re-arm with `updateSettings`.
- S2 stays armed after a peer alarm until an `OFTReceived` from the watched EID arrives, and `resetRun` does not
  disarm it. The next inbound transfer of that token, even a legitimate one, then starts a confirm phase (one reactive
  tx, one `onConfirm` callback) and S2 disarms. That phase sells the rest of every holder still in `AlarmExited`, for
  example after an alarm with a portion below 100%. Holders who are `Done` or re-armed are not sold by it.

**Not tested on testnet before submission:** batching across callbacks (a `Progress` event starting the next batch
needs more holders than one callback serves; covered by unit and fork tests only) and attack ordering B (`PRD.md`,
M12). The testnet runs had one holder (Run 3) and two
holders (Run 4, delegate drill).

### Dependencies

All versions are pinned exactly. npm versions are locked in `contracts/package-lock.json` (`contracts/.npmrc` sets
`save-exact` and `legacy-peer-deps`, so only the packages listed below are installed). Submodule commits are pinned in
git and in `contracts/foundry.lock`.

| Dependency | Version | Source | License (as declared by the package) | Used for |
|---|---|---|---|---|
| Solidity compiler | 0.8.30 | `foundry.toml` | GPL-3.0 (compiler, not linked) | All contracts |
| `forge-std` | v1.17.0 (`f3dae6e`) | git submodule | Apache-2.0 OR MIT | Tests and scripts |
| `reactive-lib-omni` | `3ade0dc` (tag v0.1.0) | git submodule | **None.** Files are `SPDX-License-Identifier: UNLICENSED`, see below | Reactive contract and callback base contracts |
| `@layerzerolabs/oft-evm` | 4.0.1 | npm | MIT | OFT |
| `@layerzerolabs/oapp-evm` | 0.4.1 | npm | MIT | OApp base |
| `@layerzerolabs/lz-evm-protocol-v2` | 3.0.168 | npm | LZBL-1.2 (package), mixed per file | Endpoint interfaces and libraries |
| `@layerzerolabs/lz-evm-messagelib-v2` | 3.0.168 | npm | LZBL-1.2 (package), mixed per file | Message library types (tests) |
| `@openzeppelin/contracts` | 5.6.1 | npm | MIT | ERC20, Ownable |
| `solidity-bytes-utils` | 0.8.4 | npm | MIT | LayerZero dependency |
| `@layerzerolabs/test-devtools-evm-foundry` (dev) | 8.0.1 | npm | MIT (package), mixed per file | `TestHelperOz5` with mocked endpoints for tests |
| `@layerzerolabs/lz-evm-v1-0.7` (dev) | 3.0.168 | npm | BUSL-1.1 | Interface imported by the test helper's DVN mock |

LayerZero documents the npm package `@layerzerolabs/oft-evm`
([OFT quickstart](https://docs.layerzero.network/v2/developers/evm/oft/quickstart)) and the Foundry test helper
`@layerzerolabs/test-devtools-evm-foundry` for a hybrid Foundry and npm setup
([TestHelper](https://docs.layerzero.network/v2/developers/evm/tooling/test-helper)). The quickstart's own Foundry
example uses git submodules instead; we use npm so versions are pinned by one lockfile.

### Licensing notes

This repository's own code is MIT licensed (see [`LICENSE`](LICENSE)). Third-party code keeps its own license:

- **`reactive-lib-omni` has no license.** The repository has no LICENSE file and every source file is marked
  `SPDX-License-Identifier: UNLICENSED` (checked at commit `3ade0dc`). We do not copy it into this repository; it is
  referenced as a git submodule and is not covered by our MIT license. It is the official Reactive Network library
  for the Omni API.
- **LayerZero protocol code uses LZBL-1.2 and BUSL-1.1 in some files.** Compiling `DemoOFT` pulls in two LZBL-1.2
  files from `lz-evm-protocol-v2` (`libs/AddressCast.sol`, `messagelib/libs/PacketV1Codec.sol`), imported by the
  official `OFTCore`. All other sources in `DemoOFT` are MIT. The BUSL-1.1 package `lz-evm-v1-0.7` is used only by
  the test helper. We do not modify or redistribute these files; they are installed from npm.
- `npm audit` reports advisories in JavaScript packages pulled in by `@layerzerolabs/oapp-evm` (`ethers` v5 and
  `ws`). Foundry only reads the `.sol` files; that JavaScript is never executed by the build or tests.

### Compiler and EVM target

`contracts/foundry.toml` pins `solc_version = "0.8.30"` and `evm_version = "prague"` for every contract. 0.8.30
satisfies LayerZero V2 (`pragma ^0.8.20`) and `reactive-lib-omni` (`pragma ^0.8.29`); both compile and the tests pass.

Neither the Reactive docs nor the Base docs name a Solidity `evm_version`. We checked the chains directly on
23 Nov 2026 by running small `eth_call` creation-code probes against each public RPC:

| Probe | Reactive Lasna (5318007) | Base Sepolia (84532) | Ethereum Sepolia (11155111) |
|---|---|---|---|
| `PUSH0` (Shanghai) | ok | ok | ok |
| `TSTORE`/`TLOAD`, `MCOPY` (Cancun) | ok | ok | ok |
| `BLOBBASEFEE` (Cancun) | **RPC error** (`method handler crashed`) | ok | ok |
| `CLZ` (Osaka) | ok | ok | ok |
| BLS12-381 precompile `0x0b` (Prague) | present | present | present |
| EIP-2935 history contract (Prague) | **no code** | present | present |
| Blob fields in block header | **absent** | present | present |

Base docs state that Isthmus, which "incorporates Ethereum Pectra EIPs", is active on Base Sepolia since
17 Apr 2025 ([Base upgrades](https://docs.base.org/upgrades/overview)). solc 0.8.30 also accepts `osaka`, but we
need no Osaka features, so we stay on `prague` as the more conservative target.

Conclusion: one `prague` profile works for all chains. **On Lasna, do not use `block.blobbasefee` or `blobhash`, and
do not rely on EIP-2935 block-hash history.** Solidity emits these only when code uses them. These are RPC probes,
not deployed-contract proofs; the first Lasna deployment (gate G1) confirms them.

### License

MIT, see [`LICENSE`](LICENSE).
