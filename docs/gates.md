# Gate results

Gates G1–G6 are defined in `PRD.md` §14. Record each result here with tx hashes and the chain of every tx. A unit
test is not evidence of on-chain behavior.

| Gate | Result | Date | Evidence |
|---|---|---|---|
| G1 | **Passed.** Basic loop and keeperless `Progress` loop (26 Nov), (iv) `DelegateSet` rate (1 Dec), (i) dynamic subscribe and (iii) `Baseline` delivery (2 Dec) | 26 Nov – 2 Dec 2026 | [G1 below](#g1) |
| G2 | **Passed, both directions.** `DemoOFT` sent Base Sepolia → Ethereum Sepolia and back, `OFTReceived` on each destination | 2 Dec 2026 | [G2 below](#g2) |
| G3 | No data yet | | |
| G4 | No data yet. First data point from G1: proxy overhead, see [G1 findings](#findings) | | |
| G5 | No data yet | | |
| G6 | **Passed (Uniswap v3).** DemoOFT/USDC pool created and seeded, swap works, `Swap` event format read on-chain | 2 Dec 2026 | [G6 below](#g6) |

All transactions below are testnet drills played by the team (Aga). Deployer: `0x0BbF1c9aEB3930dEb3B0a58501595aBC750c160C`.

## G1

### Contracts

| Contract | Chain | Address | Deploy tx |
|---|---|---|---|
| `G1Reactive` (callback gas limit 300,000) | Reactive Lasna (5318007) | `0xb5d279B63f40c3E0e24B53F058564658CFd90414` | see `contracts/broadcast/DeployG1Reactive.s.sol/5318007/run-latest.json` |
| `G1Receiver` | Base Sepolia (84532) | `0xb5d279B63f40c3E0e24B53F058564658CFd90414` | see `contracts/broadcast/DeployG1Receiver.s.sol/84532/run-latest.json` |
| `BaselineReporter` | Ethereum Sepolia (11155111) | `0xa8d533CC18c07663c385b7FBbe64D82b86D7d7AD` | `0xb1c143f57361e966a7dda3c9b4e40a92c1114225f9fe09ef8de2de431389b411` |

The two G1 contracts share an address only because the deployer's nonce was the same (2) on both chains.

`configure` on Lasna: `0x6e467e3d38037d45606f4219a1ad03f1a5168fe129a7a75ee6e916dc816b9ac3`.

### Run 2: basic loop and `Progress` loop (passed)

`ping(3)` on Base Sepolia. Each later round was triggered only by the `Progress` event of the previous callback. No
script or bot sent anything after the ping.

| Step | Chain | Tx | Block | Block timestamp (UTC) |
|---|---|---|---|---|
| `Ping(3)` (origin) | Base Sepolia | `0x7e2571adf2638b371b75016eae27e2790a57c1cea26c6e1c98160075a0ebdc03` | 63808727 | 1795683614 (09:00:14) |
| reactive tx, round 3 | Lasna | `0x69142fa0d52fc8745951c2ba021c768effa302055c754588823fff59635b2a67` | 9285198 | 1795683613 |
| callback `onRound(3)` → `Progress(2)` | Base Sepolia | `0x771bf2c27ad99bdc7cce61fd67ffc850809ef31dcbca31a5aafc2b369b0dd392` | 63808736 | 1795683616 |
| reactive tx, round 2 | Lasna | `0x7f38f484c71ac9d430b27f3302c7a7e3d627f3824beeaeba36c640c9d9cab79e` | 9285199 | 1795683614 |
| callback `onRound(2)` → `Progress(1)` | Base Sepolia | `0x807e41331509ee94af4170fc1070fa270ce4cf7b5d87ee869be4b89bb744b12a` | 63808739 | 1795683616 |
| reactive tx, round 1 | Lasna | `0x83c3f7f0de2edfd07709cb4593b254108eb56abf194e5ce918aed75c4cbcde37` | 9285200 | 1795683616 |
| callback `onRound(1)` (last) | Base Sepolia | `0xb953f95bf0a43aa01f931a601afd823d5e4a370774179b3bdff0c209c71a5669` | 63808744 | 1795683617 |

Each reactive tx emitted `CallbackRequested` with the origin tx hash shown in the row above it. After the run,
`roundsReceived()` = 3, and `debt()` = 0 for both contracts.

**Timing (one run, n = 1; not a latency report).** On Base Sepolia, the origin `Ping` and the first callback are 2 s
apart, and the third callback is 3 s after the origin. Both chains report whole-second timestamps, and the Lasna
block that handled the ping is stamped 1 s *before* the origin block, so the clocks of the two chains are not aligned
to the second. Only the Base-to-Base differences are used. The G5 latency report needs more runs (p50, p95, n).

### Run 1: callback ran out of gas (failed, fixed in run 2)

Same setup with a callback gas limit of 200,000 (`G1Reactive` `0xE6557F67970aB4D984726D410aD7F2cdb7b7ef56` on
Lasna, `G1Receiver` at the same address on Base Sepolia).

- `ping(3)` on Base Sepolia: `0xdcd9963fe7d0b451266386b42f1a4e171e1c2de4376ed30c1ee4c47974c37fe0`.
- `react()` ran on Lasna and requested the callback: `0xdf70fc02c6ad2d731ce7177e390c7ccd8adc0769d0f0ffc1d6865a1cee7cce53`.
- The callback proxy delivered it on Base Sepolia: `0x120b83b9f9030661c0a9a711a54e68e76fdbb63f0ae18aaf38dc5c2676f4468a`.
  The trace (`cast run`) shows `onRound` received **24,190 gas** and hit `OutOfGas` after `RoundReceived`. The proxy
  emitted `CallbackFailure(address,bytes)` and still charged the receiver 728,230,800,000 wei through `pay()`.
- `getCallbacks(reactiveTxHash)` on the system contract returned `[]` both before and after the delivery.

These contracts have no withdraw function, so about 0.99 lREACT and 0.0002 ETH stay in them. Run 2 contracts have an
owner-only `withdraw`.

### Findings

1. **The requested callback gas limit is the gas limit of the whole proxy transaction, not the gas the callback
   receives** [Fact: run 1 trace]. With 200,000 requested, the proxy tx had `gasLimit` 200,000 and forwarded 24,190 gas
   to the callback, so about 176,000 went to proxy overhead and the post-call payment reserve. The first `onRound`
   needs about 37,300 gas (unit test, cold storage). `AlarmExecutor`'s callback limit (G4) must add this overhead on top
   of the swap cost. Whether the overhead is fixed or scales with the limit is not measured yet.
2. **A failed callback is still charged.** The proxy catches the failure, emits `CallbackFailure`, and calls `pay()` on
   the receiver [Fact: run 1 trace]. This matches the docs and the "no revert per user" rule for the executor.
3. **Cost of one small callback on Base Sepolia:** 728,230,800,000 wei (about 0.00000073 ETH) in run 1. Receiver
   balance went from 100,000,000,000,000 to 98,078,715,193,840 wei over the three run-2 callbacks (about 0.00000064 ETH
   each) [Fact: balance reads].
4. **`getCallbacks(reactiveTxHash)` returned an empty array even after the callback was delivered** in run 1. Do not
   use it as the only delivery check. The receiver's own events and the proxy's `CallbackFailure` event are reliable.
5. **Ethereum Sepolia contract creation costs much more gas than `forge` 1.7.1 simulates.** For `BaselineReporter`,
   the Ethereum Sepolia node estimated 1,783,290 gas while Base Sepolia estimated 279,507 for the same bytecode. Two
   broadcasts with forge's own gas limit (358,992) ran out of gas: `0xc13893dd30c360f5de7f5fae494217dce824bd34b2c24d6e2188aa5e46f40caa`
   and `0x2697dba9385ccfc4710d75fafd2ceb3339fc6d7f1610eb211b58f8bd866e9f76`. Deploying with `--skip-simulation`, so that
   the node estimates the gas, worked. **Use `--skip-simulation` for deploys on Ethereum Sepolia** (this affects
   `DeployDemoOFT` for G2). Why Sepolia charges more is not verified.
6. The public Ethereum Sepolia RPC `https://ethereum-sepolia-rpc.publicnode.com` often answered `block not found`
   during `forge script` simulation. Retrying a simulation is safe; retrying a broadcast is not (check `cast nonce`
   first).

### G1 (i) + (iii): dynamic subscribe and `Baseline` delivery (2 Dec 2026)

Token X: `DemoOFT` on Ethereum Sepolia, `0x8001E313bc10119856AbF33701574cd79800f810` (from G2).

| Step | Chain | Tx | Block timestamp |
|---|---|---|---|
| `watch(DemoOFT)` emits `Watch` | Base Sepolia | `0xbec9f63c7f10246f62d9ee7e5e083cfb501b398d2f97abbf3209ac749581f117` | 1796181966 |
| reactive tx: `react()` subscribes to `Baseline` (topic1 = token), emits `Subscribed` (G1 i) | Lasna | `0xd90e820455404f083a502dee4f4950d83881e78503514ae3479894590ddeb308` | 1796181965 |
| `BaselineReporter.report(DemoOFT, 40245)` emits `Baseline` | Ethereum Sepolia | `0xd8d7f85dee2c77e1c453dfc7653481d239297907988f0c1031fefa80b6434147` | 1796182008 |
| reactive tx: `react()` requests `onBaseline` and unsubscribes (`CallbackRequested`, `Unsubscribed`) (G1 iii) | Lasna | `0xffa7d82b9646454687968acbfa4c40f5881ae1f31336b7ead0108165c5ce028f` | 1796182008 |
| callback `onBaseline` emits `BaselineReceived` | Base Sepolia | `0x68cae012e1ff2629c886cd1a9009bdd8bef594e0f08b7210f8ad2c6cb011d731` | 1796182010 |

[Fact: on-chain read after the callback] `G1Receiver.baselines(DemoOFT)` = (40245, peer `0x…8001e313bc10119856abf33701574cd79800f810`,
delegate `0x0BbF1c9aEB3930dEb3B0a58501595aBC750c160C`, true): the Ethereum Sepolia token's peer for Base is the Base
`DemoOFT` and its delegate is the deployer, read on-chain by the reporter.

Timing (n = 1, block timestamps, `scripts/latency.sh`): `report` on Ethereum Sepolia to the callback on Base Sepolia
2 s. The Lasna block of the subscribe tx is 1 s *earlier* than the Base `watch` block, which shows the clock
difference between chains; cross-chain values are accurate to about ±1 s.

### G1 (iv): `DelegateSet` frequency on the testnet endpoints (1 Dec 2026)

`AlarmReactive` subscribes to `DelegateSet` on the whole EndpointV2 of both chains, because the event has no indexed
params (`PRD.md` §7.4). Every `DelegateSet` from any OApp therefore runs `react()` on Lasna. Counted with
`bash scripts/count-delegateset.sh` (read-only `eth_getLogs` on `0x6EDCE65403992e310A62460808c4b910D972f10f`,
topic0 from `PRD.md` §20.2), no failed chunks:

| Chain | Blocks | Time span (block timestamps) | `DelegateSet` logs | Unique senders |
|---|---|---|---|---|
| Base Sepolia | 65,950,378 – 66,058,377 (108,000) | 21,600 s (6 h) | 3 | 3 |
| Ethereum Sepolia | 12,243,440 – 12,250,639 (7,200) | 92,640 s (~25.7 h) | 26 | 25 |

[Fact: the counts above.] About 0.5 per hour on Base Sepolia and 1 per hour on Ethereum Sepolia in these windows.
[Inference] At that rate the endpoint-wide subscription adds roughly 30 `react()` calls a day, each returning right
after the sender lookup, so it is not a cost risk. The lREACT cost per `react()` call is not measured yet (G4). Two
windows on one day are a sample, not a guarantee: a burst of OApp deployments would raise the rate.

`sepolia.base.org` limits `eth_getLogs` to 200 blocks per request (about 40 s of Base Sepolia blocks), so the Base
count uses 200-block chunks.

## G2

### G2: OFT messages both ways, Base Sepolia ↔ Ethereum Sepolia (2 Dec 2026)

`DemoOFT` is at the same address on both chains, `0x8001E313bc10119856AbF33701574cd79800f810` (same deployer nonce).
Owner and delegate: the deployer.

| Step | Chain | Tx | Block |
|---|---|---|---|
| Deploy `DemoOFT` (gas used 2,860,638) | Base Sepolia | `0x41208ec91af92a85e83fc3a1af4e816b6f74cc985505cf0873b356d370eb675b` | |
| Deploy `DemoOFT`, `--skip-simulation` (gas used 19,756,184) | Ethereum Sepolia | `0xf6a6c8da1c686b2b024bc42cf6a62b182e6661babd7f2d39cea66cce9bf1a9b1` | |
| `setPeer(40161, DemoOFT)` | Base Sepolia | `0x9637678969b677c27f09cd0cfd897871dfbd086d7549727a5c618471ba6cb7bf` | |
| `setPeer(40245, DemoOFT)` | Ethereum Sepolia | `0x5e0accbcda043a6f70a5a95892dc9b788955ac3be50563d6985ad5348e249a72` | |
| Send 100 tokens to EID 40161, `lzReceive` gas 400,000 | Base Sepolia | `0x1571084d1c45af176fd06e3993fc6a4461464d7848be01142fcc3ab171a1c4c6` | 66,299,006 |
| `OFTReceived`, GUID `0x6e5b5379…c947d118` | Ethereum Sepolia | `0x2b89cb7b4cebaff5db0344bd3004c7e17d6b6f77cef6eb204fe1a20567836a65` | 12,254,318 |
| Send 100 tokens to EID 40245, `lzReceive` gas 200,000 | Ethereum Sepolia | `0x8f813fe16c7187f83ecc8b803cf05ab7dd5d2d079e48585ef529fbf3fb351d2c` | 12,254,309 |
| `OFTReceived`, GUID `0x006a44ac…c9d12236` | Base Sepolia | `0xc9d084cda41901e28c098aca4f4e162a9d8db517cf6ef565ace5378e1cb97c15` | 66,299,553 |

[Fact: the txs above.] Both directions deliver with the default LayerZero testnet config. Send to `OFTReceived`, from
block timestamps (`bash scripts/latency.sh`): Base → Ethereum Sepolia 146 s, Ethereum Sepolia → Base 83 s (n = 1 each).
LayerZero fees: 98,985,471,650,703 wei (from Base) and 104,019,488,596,558 wei (from Ethereum Sepolia).

Findings:
1. The first Base Sepolia deploy was not sent: the wallet held 0.0000992 ETH and the node wanted 0.000205 ETH for gas
   limit × max fee. The deployer was topped up with 0.01 ETH through the Base Sepolia `L1StandardBridge`
   `0xfd0Bf71F60660E2f608ed56e1659C450eB113120` (on-chain: `version()` 2.8.0, `OTHER_BRIDGE()` = `0x4200…0010`),
   tx `0xdb6f84ec86940a45d657c46a3b6877d3b2d4aec6304e4be5c3a701f65bc295b1` on Ethereum Sepolia. It arrived on Base
   Sepolia about 4 minutes later.
2. The `DemoOFT` creation on Ethereum Sepolia used 19,756,184 gas, above 16,777,216, and was accepted.
3. Toward Ethereum Sepolia only 400,000 `lzReceive` gas was tried. Whether 200,000 is enough there is still open.
4. A cross-chain message takes minutes (83–146 s here), far longer than the G1 Reactive loop (2–3 s on Base
   Sepolia). [Inference] In scenario (a) most of the time between the attack on chain X and fake tokens on Base is
   LayerZero delivery, not our loop.

Unblocked by this: G1 (i) and (iii), G6, and the drills (all recorded below or above).

## G6

### G6: DemoOFT/USDC pool on Uniswap v3, Base Sepolia (2 Dec 2026)

Pool: `0x467FfbF78682C91289FF152Ff776e732b115b59B`, fee 3000. token0 = USDC `0x036CbD53842c5426634e7929541eC2318f3dCF7e`,
token1 = `DemoOFT` `0x8001E313bc10119856AbF33701574cd79800f810`. Full-range position NFT 86136, seeded with 10 USDC and
100,000 DEMO (starting price 0.0001 USDC per DEMO).

| Step | Chain | Tx |
|---|---|---|
| Get USDC: 0.003 ETH → 24.199555 USDC through `SwapRouter02` in the existing WETH/USDC 0.3% pool `0x46880b404CD35c165EDdefF7421019F8dD25F4Ad` | Base Sepolia | `0x74f8ed827f7e12cb59d58a628efd395a181a1c21da248e985169f3430541b758` |
| `createAndInitializePoolIfNecessary` | Base Sepolia | `0xde7a8358a3d77299a3422be8741283485191b7e7d6d0d52c16d1863d9a98c03c` |
| approve USDC, approve DEMO | Base Sepolia | `0xf0bf42dd83a454403a7437ca683c1d362798034989f0e718e7cb64564868a8a8`, `0xca7ee37924e5569f2b0f148bb4483c1cf36c057da6f634538e475513cd161c33` |
| `mint` full-range position | Base Sepolia | `0x077fb5a47cd0e8f157f560c531bbade1e40b1e4c8488510110034fc8ba027167` |
| `SwapDemoPool`: sell 1,000 DEMO, received 0.098715 USDC (block 66,302,031) | Base Sepolia | `0x5e4cb2317cd99029e7f31f3ce79f21e7c98ccfda24861a68a79e41e3d393580d` |

`Swap` event read from the swap receipt [Fact]:
- topic0 `0xc42079f94a6350d7e6235f29174924f928cc2ac818eb64fed8004e115fbcca67` =
  `keccak256("Swap(address,address,int256,int256,uint160,uint128,int24)")`.
- Two indexed params: topic1 = sender (`SwapRouter02` `0x94cC…2bc4`), topic2 = recipient (the deployer). `opCode` 3.
- Data, five 32-byte words: amount0 (−98,715, USDC out), amount1 (+1,000e18, DEMO in), sqrtPriceX96
  (`0x6051787ffffffffffffb3332a57517a`), liquidity (1e15), tick (368,630).

This matches what `AlarmReactive` decodes (sqrtPriceX96 in word 2, data length 160 bytes). With DEMO as token1,
`ExitMath.priceFromSqrtPriceX96(sqrtPriceX96, false)` gives about 9.8e19 (USDC units per DEMO wei, scaled by 1e36),
which is 0.000098 USDC per DEMO, the same as the pool price computed off-chain from sqrtPriceX96 [Inference: computed
off-chain with the same formula, not run on-chain].

Getting USDC by swap instead of the Circle faucet: the faucet needs a browser and captcha. A testnet ETH → USDC swap in
an existing Uniswap pool works without it.
