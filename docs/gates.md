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

## AlarmReactive on testnet (2 Dec 2026)

First run of `AlarmReactive` on Lasna. `AlarmExecutor` does not exist yet, so the executor is `AlarmProbe`
(`src/gates/AlarmProbe.sol`, gate only): it emits the `IAlarmExecutor` events, receives `onAlarm`/`onConfirm`, holds no
user funds and swaps nothing. That `AlarmReactive` deployment is bound to the probe (`setExecutor` runs once), so the real
executor needs a fresh `AlarmReactive`. All roles are played by the team (drill).

Contracts: `AlarmReactive` `0x8633690B932B418210ae101574Da817BcEf2404F` (Lasna, funded 0.1 lREACT), `AlarmProbe`
`0xc52e3a55e34aD13f13597C79eE3fe37A837bfe37` (Base Sepolia, 0.002 ETH), `AttackerPeer` (drill only)
`0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9` (Ethereum Sepolia). Token: `DemoOFT` and pool from G2/G6.

| Step | Chain | Tx | Block timestamp | Reactive tx gas used |
|---|---|---|---|---|
| Deploy `AlarmReactive` (`--legacy --with-gas-price 112 gwei`) | Lasna | `0x68065b21a52696e8f722f58b1524491380ed078a29666d2a23719d62a08459a1` | | |
| Deploy `AlarmProbe` | Base Sepolia | `0x0111f0e139058446d81e39f95ebf3cf776a2b06f43cf000a74bc6405d8362c62` | | |
| `setExecutor(probe)`: 5 static subscriptions (77,721 gas) | Lasna | `0x63a50680396a996dbac1185d32dd2c01941d515eaa69a3122f649da21980e72d` | | |
| `register(DemoOFT, 40245, 40161, pool)` emits `Registered` | Base Sepolia | `0x06a0a335ea9864956295e29d88d5fc30622b6c6f3719669422bc7dbce713ec17` | | |
| reactive: `TokenTracked`, 4 dynamic `subscribe` (PeerSet × 2, Swap, Baseline), Base peer and delegate baselines | Lasna | `0x2ddb7d118231b6654bc10e17eae03c0892d7ce48c80e4e44cb8b9169fc7fc135` | | **322,762** |
| `BaselineReporter.report(DemoOFT, 40245)` | Ethereum Sepolia | `0x6ea4ec5d6b8f75d8875200947362c1addef99fa05a3cb49eaa7b993e0824ad29` | | |
| reactive: chain X peer and delegate baselines, unsubscribe `Baseline` | Lasna | `0xe6d2c13f23c253d4033a431aa2ad5bf9e04cd27d2330283517aeacca0d00fe5b` | | **157,874** |
| Swap 100 DEMO in the pool | Base Sepolia | `0xeb1d6ca2cc436203c68b64e6a9329e4cf88e8cbd9cc10fb56ff63456e42feb7f` | | |
| reactive: `RefPriceUpdated` (9.78e19 = 0.0000978 USDC per DEMO) | Lasna | `0xd9c5b81ead95487a0d5424da5cd9ef4eb7ba178a6e5ec30ae9e058ae81986b65` | | **126,214** |
| Deploy `AttackerPeer`; `setPeer(40245, DemoOFT)` (the first try ran out of gas at 100,000: `0x85e6d097…1276a23`; 129,535 used) | Ethereum Sepolia | `0xbd211cd6e07589631b371db2d70e76533fc114de2dac316e4402733ec52f1d9a`, `0x4010209442cf4040aa38bc87a164876939b5d187286d0a00e311f0d28a7aacd2` | | |
| **Hijack:** Base `DemoOFT.setPeer(40161, AttackerPeer)` emits `PeerSet` | Base Sepolia | `0x78484d3b12d5da0495975f7f2fb1d260fb070652fc0fd0f8d2e833133cc45d3e` | 1796182914 | |
| reactive: `PeerBaselineSet`, `Alarm(reason 1, exitStarted)`, `S2Armed`, `CallbackRequested(onAlarm)` | Lasna | `0xea94d6831d64ecb5d6d63fc5a4d86e81f91db7cd23d088d9139d826cef0b7866` | 1796182913 | **201,674** |
| callback `onAlarm(reason 1, refPrice 9.78e19, refTs 1796182748, cursor 0)`; probe emits `ExitCompleted(1)` | Base Sepolia | `0x6e698e6794a016f3230a564cb0ba88673577e71bf60c9b2f70e756e8ff0ffeab` | 1796182915 | |
| Fake mint 500,000 DEMO toward Base | Ethereum Sepolia | `0x56f7c9ec3ecc2f115bf5443498814f124c26574c3bb6768c1934eac4cc655fae` | 1796182968 | |
| `OFTReceived` from EID 40161: 500,000 fake DEMO minted to the holder | Base Sepolia | `0x291464937a7610cfc72c5060198fd01695e492702c5dad2fcc42d57a5cdf687d` | 1796183068 | none (see finding 2) |

**Results [Fact: the txs above]:**
- S1 works end to end: the peer hijack on Base reached `onAlarm` on Base **1 s** later (block timestamps, n = 1), with
  the correct reason and the pool reference price.
- `react()` stays far under the 900,000 reactive-tx cap on every path run: 322,762 (`Registered`, the heaviest),
  201,674 (alarm), 157,874 (baseline), 126,214 (`Swap`).
- The fake mint took 100 s from Ethereum Sepolia to Base (LayerZero delivery).

**Findings:**
1. **A reactive tx costs about 0.013–0.032 lREACT** (gas used × 100 gwei Lasna base fee). Four reactive txs plus the
   callback charges used up the 0.1 lREACT funding: after the alarm, `debt()` was 22,785,300,000,000,000 wei against a
   balance of 15,766,900,000,000,000. [Inference] Funding for the judging window must be several lREACT, not 0.1.
2. **Events that arrive while the contract is in debt are dropped, not replayed.** `ExitCompleted` (1796182915),
   `OFTReceived` from the fake mint (1796183068), and a swap (`0x9930e02b…25575355`, 1796183251) produced no reactive
   tx. After `depositTo` cleared the debt (`0xd2d47c17f66e0e7f042ebd34645c5154e5063d23cefbacb81d9d2cf4423c96c2`,
   1796183372, 0.25 lREACT; debt 0, reserves 0.2272 lREACT), none of them was processed in the next ~5 minutes.
   Effect: `exitRun(DemoOFT)` stayed in the alarm phase, so this deployment ignores new exits for that token, and S2
   never ran. Fix: owner-only `resetRun` in `AlarmReactive` (decided 2 Dec, see `CONTEXT.md` §5), and fund generously.
3. Lasna deploys: forge's default fee (2 × base fee) made the upfront cost 0.85 lREACT for a 3.76M-gas deploy. A fixed
   legacy gas price of 112 gwei cut the upfront amount to what the deploy really costs (~0.42 lREACT).
4. `G1Reactive.withdraw(0.45 lREACT)` reverted although `eth_getBalance` showed 0.46; 0.4 worked
   (`0x1e3793c6d1ff7de7e4f0878d987fb09831b8732d3c32fd04e05980d77b8ba249`). Afterwards the balance was 0.0306, so part
   of the reported balance was already owed for earlier reactive txs.

S2 was then proven on a second, funded deployment with `resetRun` (next section).

### Run 2: full S1 + S2 loop, scenario (b), ordering A (2 Dec 2026)

Second deployment, from `gate/alarm-probe` (includes `resetRun`): `AlarmReactive` v2
`0xF9c3497723FC30980E975f6B4e39DBc5B490e209` (Lasna, funded 0.6 lREACT), `AlarmProbe` v2
`0x4D9717Bb909Fa8eAd509a6a5d58580cDe4a3e7Bb` (Base Sepolia, 0.0015 ETH). Same `DemoOFT`, pool and `AttackerPeer`.
lREACT came from the Reactive faucet: 0.012 Sepolia ETH → 1.2 lREACT
(`0x88d7f4b2415b414ae4f9ec2224cb56573861ba037cf9e41eec9b34ea7b5567b2`, Ethereum Sepolia). Before the run, the Base
`DemoOFT` peer for 40161 was restored to the real Ethereum Sepolia token
(`0xfdf50dee8c5492ec00d75c1df5279b575cae925e9ad10aec7986070a5ee82cc8`).

| Step | Chain | Tx | Block timestamp | Reactive tx gas used |
|---|---|---|---|---|
| Deploy `AlarmReactive` v2 | Lasna | `0xd7b02b7114a9bd2d4149ae6b464c1590778b69627ae7f6660ceb0bfe45933861` | | |
| Deploy `AlarmProbe` v2 | Base Sepolia | `0x663332a09c3ebe33c3511b15703d4521ab76ec663c811557daa86d69b192b9eb` | | |
| `setExecutor` (5 static subscriptions) | Lasna | `0xebcd8df8699b54f8d3e2e9bc154fabd5d2b798c2d7d97db70c8971ceb86acef1` | 1796184438 | 77,721 |
| `register` → reactive: `TokenTracked`, 4 subscriptions, Base baselines | Base Sepolia → Lasna | `0x15d5da90e9fa650aeb01c541950e9e38e977097b227872bb3d58d398169f5495` → `0xdc855715a0b2b64c1f215a4aeeafe1ba8f44be729740000f0ec895b7ce488de9` | 1796184455 | 322,752 |
| `report` → reactive: chain X baselines, unsubscribe `Baseline` | Ethereum Sepolia → Lasna | `0x87bfafe69d6901310cc391726c2754dfb35db286b8ca44c94a763d61a493c2e6` → `0xa885335c4026fb48b6bf1870042007c9bdb1915dfe031dce74a254892f1358cb` | 1796184480 | 157,864 |
| Swap 50 DEMO → reactive: `RefPriceUpdated` (9.77e19) | Base Sepolia → Lasna | `0xc39e77d92bf02d20ae28416c5b89c47d3df1f58ab283def580b74b21b0d2dee6` → `0xa597ec5568ab65495f6f408d681380816616d7301e1a6c7e3398b86028cb21f0` | 1796184497 | 126,192 |
| **Hijack:** Base `setPeer(40161, AttackerPeer)` | Base Sepolia | `0x643a9ab77344fbd34d230d081645cb5bea1576f0a8a3e842435870d9d26cf021` | **1796184557** | |
| reactive: `Alarm` (reason 1), `S2Armed`, `CallbackRequested(onAlarm)` | Lasna | `0xa8f2f6df67ca73e6dcd1f2b7b8773406adf52d6d5ed56407e4b65a6bd0be45b7` | 1796184557 | 187,776 |
| callback `onAlarm`; probe emits `ExitCompleted(1)` | Base Sepolia | `0x903dfff3c991a4f2e25c53540a721bf787dc75c2b2dd0b2d019d987420c93269` | **1796184558** | |
| reactive: `ExitRunEnded(1)`, run back to idle | Lasna | `0xc5259f3642ada29da776bcf8eeac55f684d624bdf80b9605266aec6dd513d867` | 1796184558 | 80,596 |
| Fake mint 500,000 DEMO toward Base | Ethereum Sepolia | `0xb9b39c04c2a1396b86bb0e909addfb801a3beb77b61b156698db70f61188dd13` | 1796184588 | |
| `OFTReceived` from EID 40161 (fake tokens minted) | Base Sepolia | `0xd54dd60a9210af57c4f77bebab6ae6e30f6c201fb29bba2eba53a2865d3c735e` | **1796184670** | |
| reactive: unsubscribe S2, `S2Confirmed`, `CallbackRequested(onConfirm)` | Lasna | `0x7b2c4362a1c5f608f924873b2fc0ed9a88c6dfe533e640b4cd1d2e0513892baf` | 1796184669 | 115,162 |
| callback `onConfirm`; probe emits `ExitCompleted(2)` | Base Sepolia | `0xa6738616275f4587b2dec385da4976c86ac212c2abd511281f4abc362db882fd` | **1796184671** | |
| reactive: `ExitRunEnded(2)`, run back to idle | Lasna | `0xda909730e3d1709ef8e928587934d098dfbe2b59d125074427bf3b71fc8b3e26` | 1796184670 | 80,474 |

**Results [Fact: the txs above]:**
- **S1:** hijack → `onAlarm` on Base in **1 s**. **S2:** fake mint lands (`OFTReceived`) → `onConfirm` on Base in
  **1 s**. Both from Base block timestamps (n = 1 each).
- **The keeperless loop closes on its own:** `ExitCompleted` from each callback reached `react()` and ended the phase;
  `exitRun(DemoOFT)` read `(0, 1, false)` (idle) afterwards. No script or keeper acted between the steps.
- Ordering A on testnet: the fake tokens arrived 113 s after the hijack (LayerZero delivery). The alarm-phase exit
  was requested 112 s before the fake tokens existed.
- Cost: 8 reactive txs used 0.135 lREACT (0.6 → 0.4647; debt 0), about 0.017 lREACT per reactive tx on average.
  Max `react()` gas 322,752.

Not covered by this run: the real executor's swaps (`AlarmExecutor` does not exist yet), the `Progress` batch loop
with real batches (proven with G1 contracts only), and ordering B.

Note: restoring the real peer after the drill (`0x552cadae1521642b278aa516ee269acf386847f31ce0de71308f84f4e9e17f4d`)
is itself a peer change, so it raises a new alarm. This is the false-alarm and re-entry case (M12 3d).

## AlarmReactive + AlarmExecutor end to end (3 Dec 2026)

First run with the real executor: `AlarmExecutor` swaps registered holders' DEMO to USDC on Base Sepolia. Fresh
`AlarmReactive` (the earlier ones are bound to `AlarmProbe`). Both from `main` at `e25abd4` (includes `resetRun` and
the SecondCap deferral). All roles are played by the team (drill). Deployer and `AlarmReactive` owner:
`0x0BbF1c9aEB3930dEb3B0a58501595aBC750c160C` (Aga, testnet wallet).

Contracts:
- `AlarmReactive` **on Lasna**: `0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9`. Same address as `AttackerPeer` **on
  Ethereum Sepolia** (same deployer and nonce on different chains); always name the chain.
- `AlarmExecutor` **on Base Sepolia**: `0xb8D1086b581d118981e25A6AeA2d98542f3B23fE`.
- Token, pool, `BaselineReporter` and `AttackerPeer`: from G2, G6 and the runs above.

Checked on-chain before `setExecutor` [Fact: `eth_call` on both chains, 3 Dec 2026]:
- `AlarmReactive`: chain IDs 84532 / 11155111, both endpoints `0x6EDCE654…72f10f`, `REPORTER` = `BaselineReporter`
  on Ethereum Sepolia `0xa8d533CC…6D7d7AD`, `STABLECOIN` = Base Sepolia USDC, `executor()` unset, balance 2 lREACT,
  debt 0, `resetRun` present in the bytecode.
- `AlarmExecutor`: `_CALLBACK_SENDER` = the `AlarmReactive` above, `_SERVICE_PROVIDER` = Base callback proxy
  `0x476F44b1…0743585`, `ENDPOINT` as above, `BASE_EID` 40245, Uniswap v3 factory and SwapRouter02 as in G6, USDC,
  fee 3000, `SWAP_GAS` 250,000, `ExitDeferred` present in the bytecode.

Source verification [Fact: Sourcify, 4 Dec 2026]: both contracts are an **exact match** (bytecode and metadata hash)
for `main` at `e25abd4`, compiled with solc 0.8.30, optimizer 200 runs, EVM `prague`. Before submitting, the local
creation code was compared byte for byte with each deploy tx input, and the constructor arguments were read from the
tail of that input.
- `AlarmExecutor`: <https://repo.sourcify.dev/84532/0xb8D1086b581d118981e25A6AeA2d98542f3B23fE>
- `AlarmReactive`: <https://repo.sourcify.dev/5318007/0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9>
- Blockscout's own verifier (Base Sepolia) returned "Unable to verify" for the same input.

| Step | Chain | Tx | Block timestamp | Reactive tx gas used |
|---|---|---|---|---|
| Deploy `AlarmReactive` (2 lREACT) | Lasna | `0x8ab28e318c8b9635642357fdbc32b4c4788bb6ef10bbdafa9cb3f517b7e5e016` | 1796299212 | |
| Deploy `AlarmExecutor` | Base Sepolia | `0x25d38d8f890b31a1fc094817e7bea737ea0322cc1549e83f75df13c45a19bf34` | 1796299313 | |

### Run 3: full loop with the real executor, scenario (b), ordering A (5 Dec 2026)

Run by Aga. One holder: Aga's testnet wallet `0x0BbF…160C` registered 100 DEMO with portion 50%, slippage 5%, mode
**`AnyPrice`**, floor 0, and no deposit. All 24 txs below succeeded. Each one was read back with `scripts/check-tx.sh`
(status, block timestamp, decoded events) [Fact: the txs below, read 5 Dec 2026]. Every `CallbackRequested` carries
the hash of its origin tx in `originTxHash`, which ties each reactive tx to the event that caused it.

| Step | Chain | Tx | Block timestamp | Reactive tx gas used |
|---|---|---|---|---|
| `setExecutor(AlarmExecutor)`: 5 static subscriptions (owner tx, not a reactive tx; 77,721 gas) | Lasna | `0x8b2d9ee6880ed4516be1794d535972b9c6f332ed2c5b35ebf7b7542f40c331f3` | 1796450141 | |
| Fund `AlarmExecutor` with 0.001 ETH for callback fees | Base Sepolia | `0x4ade489b6b71f8c8b2cb454611cc4a3920e17a469fd429d2133dc6bba7bea2fc` | 1796450611 | |
| `DemoOFT.approve(AlarmExecutor, 100 DEMO)` | Base Sepolia | `0x882ba7050e60c8f79506999c8cea273ab518cba26a2539ae74cd0378ad21e702` | 1796450888 | |
| `register(DemoOFT, 40161, 5000, 500, AnyPrice, 0)` emits `Registered` | Base Sepolia | `0x6df6f8292db2324f867cf3eaf16d25d5ab774b18898192b8a58169d357664122` | 1796450905 | |
| reactive: `TokenTracked`, 4 dynamic subscriptions, Base peer and delegate baselines | Lasna | `0xf8c7a4b715dc71927c5191bccc10a5a6e44e23fc4a759d7496032d2b6ef42f51` | 1796450904 | 322,752 |
| `BaselineReporter.report(DemoOFT, 40245)` | Ethereum Sepolia | `0x43da3ccba464eb156fae93b99426f55becf0eea1d8f92bd0cbbac0798c259e53` | 1796450964 | |
| reactive: chain-X baselines, unsubscribe `Baseline` | Lasna | `0x25b593dbd90ea878f684c2f520a08a280e1007f339ed8892d7bc1ce873fc88af` | 1796450963 | 157,876 |
| Swap 50 DEMO in the pool (sets the reference price) | Base Sepolia | `0xa25ec7a9019629eb928047d14eb133511f7c0c7c90deadfafa6c5ec6a467e203` | 1796451063 | |
| reactive: `RefPriceUpdated` (9.763e19) | Lasna | `0xf15b98b8daadde3324aaf40a1ddd65c369a5afdc95016e794946876e40e15095` | 1796451062 | 126,180 |
| **Hijack:** Base `DemoOFT.setPeer(40161, AttackerPeer)` emits `PeerSet` | Base Sepolia | `0x04b98c2e02a1d9dabcf5a4e5707ef27d73025c63307ebf52e2145c08e154ef29` | **1796451227** | |
| reactive: `Alarm` (reason 1), `S2Armed`, `CallbackRequested(onAlarm, originTxHash = hijack)` | Lasna | `0xec644b0162db05a447c86dc59418f4760441dfb97dc2c450e7ec76a30d80e10f` | 1796451227 | 187,776 |
| callback `onAlarm`: **50 DEMO → 4,864 USDC units (0.004864 USDC) to the holder**, `ExitExecuted`, `ExitCompleted(1)` (260,343 gas) | Base Sepolia | `0x13ece33ae57fcaa9590e82f2096a1927624d1024c7a8758d187143a11c3548e6` | **1796451229** | |
| reactive: `RefPriceUpdated` from the exit swap itself | Lasna | `0x8ec80c593ec6087fa1039544b95ad0f9ba0dc29bc1acd6b7f66bd9b733933afa` | 1796451228 | 91,968 |
| reactive: `ExitRunEnded(1)` | Lasna | `0xe30e0fb9498e321f8e0fbbe3a9d8b3d14d537e0c8c6a266aef024b5017270ffb` | 1796451228 | 80,584 |
| Fake mint: `AttackerPeer` sends 500,000 DEMO toward Base (`FakeMintSent`) | Ethereum Sepolia | `0xb0cc468a5fc0147b3c3af97b11a2c209205c8b239845a80807de65fa4848f65e` | 1796451348 | |
| `OFTReceived` from EID 40161: 500,000 fake DEMO minted to the holder | Base Sepolia | `0x4475e1c15f4056fe89f832d7c870a0c64c149d46d45a7934fbe327c25aab9810` | **1796451421** | |
| reactive: unsubscribe S2, `S2Confirmed`, `CallbackRequested(onConfirm, originTxHash = OFTReceived tx)` | Lasna | `0x9c54ddc70e8c2009117fac2ef3092c4c3ff4e01770c548f6b8ee1d6a8184a106` | 1796451420 | 115,162 |
| callback `onConfirm`: **the other 50 DEMO → 4,859 USDC units to the holder**, `ExitExecuted`, `ExitCompleted(2)` (225,710 gas) | Base Sepolia | `0xb388e971617c90a106655abe81b6762d0454754f5c83779bc64f9ffeb18adf55` | **1796451422** | |
| reactive: `RefPriceUpdated` from the exit swap | Lasna | `0xc6158995601108a215b226c234010245b78aeeb600b6d5cb31af672362f4213c` | 1796451421 | 91,992 |
| reactive: `ExitRunEnded(2)` | Lasna | `0x0dfc28574e28b0768e9b05c7aba6c59a84d14c165b41d818f95bd9f93c3d97b5` | 1796451421 | 80,474 |
| Restore: Base `DemoOFT.setPeer(40161, DemoOFT on Ethereum Sepolia)` | Base Sepolia | `0x762f2cd28d6e0e5f2978c4cbc90883fc7fed77f1dbf9cf95bb10247c3d5bbdc1` | 1796452347 | |
| reactive: `Alarm` (reason 1), `S2Armed`, `CallbackRequested` (see finding 1) | Lasna | `0xd6c756072a74ee9e0fc98fb16dbb5717ed6fcc46ad46f05fcb17e140d22fb8e7` | 1796452346 | 133,664 |
| callback `onAlarm`: holder already `Done`, nothing sold, `ExitCompleted(1)` (94,431 gas) | Base Sepolia | `0x06ff1584065223f3a72117a14f530962a4223d8398bed85a4e9653baac624b7b` | 1796452348 | |
| reactive: `ExitRunEnded(1)` | Lasna | `0x1e65e404eb20dfd964b604008ab88d9948b6e5087a5e38bc8ba4d835e501a50f` | 1796452347 | 80,596 |

**Results [Fact: the txs above]:**
- **The full loop runs with the real executor.** The hijack on Base reached a real swap to USDC on Base, and the fake
  mint reached a second swap of the remainder. No script or keeper acted between the steps.
- **Latency, Base block timestamps (n = 1 each):** hijack → `onAlarm` **2 s**; fake tokens minted (`OFTReceived`) →
  `onConfirm` **1 s**.
- **Proceeds go only to the holder.** In both callbacks the pool's `Swap` has `recipient` = the holder, and the USDC
  `Transfer` goes from the pool to the holder in the same tx. The router approval is reset to 0. Afterwards
  `AlarmExecutor` holds 0 DEMO and 0 USDC.
- **Ordering A:** the fake mint was sent 121 s after the hijack and arrived on Base 194 s after it (LayerZero
  delivery). The alarm-phase exit had sold half of the position 192 s before the fake tokens existed.
- **Cost:** `AlarmReactive` went from 2 to 1.7862 lREACT (0.2138 for `setExecutor` and 11 reactive txs, debt 0).
  `AlarmExecutor` paid 0.0000046 ETH for 3 callbacks (0.001 → 0.000995362 ETH). Max `react()` gas 322,752.

**Not shown by this run:**
- Price protection. The holder chose `AnyPrice`, so every `minOut` was 0. The ladder, the floor and the slippage
  limit ran only in unit, fork and integration tests.
- Batching across callbacks (one holder only), scenario (a), the delegate drill, and an unregistered comparison wallet.

**Findings:**
1. **Restoring the peer is an alarm too.** At the hijack the baseline moves to the attacker's peer. Setting the real
   peer back is a change against that baseline, so it raised `Alarm` (reason 1) and re-armed S2. The holder was already
   `Done`, so nothing was sold. A holder who re-arms with `updateSettings` **before** the restore would be sold by it.
   Drill order: restore first, then re-arm.
2. **S2 stays armed after the run.** `s2Watch(DemoOFT)` read `(84532, DemoOFT, 40161, true)` after the restore
   [Fact: `eth_call` on Lasna, 5 Dec 2026], because the restore re-armed it. S2 is one-shot
   (`AlarmReactive._onOftReceived`): the next `OFTReceived` from EID 40161 on Base `DemoOFT`, even a legitimate bridge
   transfer, disarms it and starts a confirm phase (one reactive tx, one `onConfirm` callback). That phase sells the
   rest of every holder still in `AlarmExited`. Nobody is in that state now. `resetRun` does not disarm S2: it only
   clears `exitRun`, and it reverts when no run is active.
3. **Chain clocks differ by about a second.** Several reactive txs on Lasna have a block timestamp 1 s **before** the
   origin tx on Base or Ethereum Sepolia that caused them (for example `register` at 1796450905, reactive tx at
   1796450904). Latency is therefore taken only between two Base timestamps.

### Run 4: delegate change on Base, price protection, two holders (5 Dec 2026)

The signal seen in The Sandbox incident: the token owner sets a new LayerZero delegate (alarm reason 3). Same
`AlarmReactive` and `AlarmExecutor` as Run 3. Run by Aga, following the fork rehearsal in PR #47. Every tx below was
read back with `scripts/check-tx.sh`; the events listed are the decoded ones. Timestamps are Unix seconds.

Wallets, all testnet only:

- A, holder: `0x0BbF1c9aEB3930dEb3B0a58501595aBC750c160C` (deployer), re-armed with `AnyPrice`, floor 0.
- B, holder: `0x8e7Fa73273E446F4703a9A2f1e490E3EBDa8A26D`, registered with `SecondCap` (mode 1), slippage 5%,
  floor 4.8e19.
- C, comparison wallet: `0xCF4D42748AF8D06657F578597B080935191D7414`, holds 100 DEMO, not registered.
- New delegate (plays the attacker): `0x3a0A27C87d3E8674a992535F0113480FD75d789d`.

| Step | Chain | Tx | Block timestamp | Decoded events |
|---|---|---|---|---|
| `depositTo(AlarmReactive)` 1 lREACT, sent to `0x…fffFfF` (see finding 3) | Lasna | `0xaf0bdb1607d475010367211cf5e0c05b9fb3862d1de12c88d6021d80f543f9f2` | 1796469356 | |
| 100 DEMO to B | Base Sepolia | `0xcb37f45a654810a9dbf7305787cbbd61f4943b0bfacead596876b239993ec119` | 1796469361 | `Transfer` |
| 100 DEMO to C | Base Sepolia | `0xa671c19844743901a512b213bee3c020ce463992f2fb837eec4a6775bc2e0936` | 1796469364 | `Transfer` |
| 0.0002 ETH to B for gas | Base Sepolia | `0xab1c7f2581fdd9eeaf1629b8abb9d079da78764c9d31fb2f677460d5f6276240` | 1796469366 | |
| A `approve(AlarmExecutor, 100 DEMO)` | Base Sepolia | `0xe2e7db786c0a6adbe76fb8daa0ea137760404663540e044b9bf459933700b991` | 1796469389 | `Approval` |
| A `updateSettings(10000, 500, AnyPrice, 0)`: re-arm | Base Sepolia | `0xbc698e2ab20dfe24b112a7c17098b33c205468c496b53d278a72a241678f54cc` | 1796469392 | `SettingsUpdated` |
| B `approve(AlarmExecutor, 100 DEMO)` | Base Sepolia | `0x6e8e6ef9fe44c04fa27dc8f4a26e4487285adb2aa72976676e3f3c7d4cb09fb3` | 1796469394 | `Approval` |
| B `register(DemoOFT, 40161, 10000, 500, SecondCap, 4.8e19)` | Base Sepolia | `0xaae2831deee46f4a3ac3226b095c7f3001ef9466a9fe3401507638e2d59d4972` | 1796469397 | `SettingsUpdated`, `Registered` |
| Swap 10 DEMO to refresh the reference price | Base Sepolia | `0xecba784f2500cf1e0f5056222919533291e6b01273b0e257a18ed89faab4c9ac` | 1796469444 | `Swap` |
| Reactive: `RefPriceUpdated` 97418981871487520403 | Lasna | `0xebef9b7da742896c83bf21a6c932dcac3fd155b0de1f7090d680b16152e76de4` | 1796469444 | `RefPriceUpdated` |
| **Hijack:** `DemoOFT.setDelegate(0x3a0A…789d)` | Base Sepolia | `0xa8605ac56be4dddc6da8aa0c3595879b706f54226bc5430db579dae0a8bf70e3` | **1796469645** | `DelegateSet` |
| Reactive: alarm (reason 3), callback requested, no `S2Armed` | Lasna | `0x2597a61e922fb9b8dc6774b441c69764c1a0f5a3d5866120879fa3e8e010776b` | 1796469645 | `DelegateBaselineSet`, `CallbackRequested` (`originTxHash` = the hijack), `Alarm` |
| Callback `onAlarm`, 347,248 gas: A 100 DEMO → 9,703 USDC units (minOut 0); B 100 DEMO → 9,684 (minOut 9,253) | Base Sepolia | `0x330f39524f867c59a0f7e22b28e7e7cda67489f2684f754ef5a8fe2dc798574d` | **1796469647** | `AlarmReceived`, 2× `Swap`, 2× `ExitExecuted`, `ExitCompleted` |
| Reactive: the two exit swaps | Lasna | `0x9369740756be70dec3630bb8ddf08635f92fe95727ec706d15224f8b5d344a0a`, `0xdecd26882daad39d11c50a0ca9275bd019a94f4fe68198b9e90911b99e6d5803` | 1796469646 | `RefPriceUpdated` each |
| Reactive: run ended | Lasna | `0x5c4ce5cfa5ff433d8f752df07c3bb4c7f8c4a813dbc0da25bcf7a35117fe338d` | 1796469646 | `ExitRunEnded` |
| Restore: `setDelegate(0x0BbF…160C)` | Base Sepolia | `0x4eeb847fda2638a0ea4d56759719f3f61c40164b20fd6fa747b53729c3b07d4e` | 1796470034 | `DelegateSet` |
| Reactive: alarm from the restore | Lasna | `0x883890f68fd59813783d27d31acddf87c6c575dc90dd44e77464a391222db625` | 1796470033 | `DelegateBaselineSet`, `CallbackRequested`, `Alarm` |
| Callback `onAlarm`: nothing sold | Base Sepolia | `0x146b4db08f1a88c7dd3bf6bee33629a75f7c24e308137214e8a5ee5d32117656` | 1796470035 | `AlarmReceived`, `ExitCompleted` |
| Reactive: run ended | Lasna | `0xd25e031ed8d91e4a9da348a38baeac18ee0b00930e91fc4a1a56fab571dab187` | 1796470034 | `ExitRunEnded` |

**Results:**

- Hijack to exit: **2 s** (1796469645 → 1796469647, Base block timestamps, n = 1). Both holders were sold in one
  callback (347,248 gas).
- **Price protection on-chain:** B's swap had minOut 9,253 USDC units, the fresh reference price minus 5%, and returned
  9,684. A (`AnyPrice`) had minOut 0.
- Each swap's recipient is the holder's own wallet (`Swap.recipient` in the callback tx).
- C was not touched: `balanceOf(C)` on DemoOFT is still 100e18 (read 5 Dec, after the run).
- The delegate alarm did not arm S2, as the code says for reasons 3 and 4.
- The restore raised a second alarm; the callback sold nothing because A and B were no longer armed.

**Findings:**

1. **The restore is an alarm** (same as Run 3 for peers). A holder armed at that moment would be sold.
2. **The ladder fallback and the stale-price floor did not run.** Both first attempts succeeded. They are covered by
   unit, fork and integration tests only.
3. **The 1 lREACT `depositTo` went to `0x0000000000000000000000000000000000fffFfF`, not to the system contract
   `0x8888…8888`.** After the run, `reserves(AlarmReactive)` reads 3.4e18 at `0x…fffFfF` and 0 at `0x8888…8888`;
   `debt` is 0 at both. The contract's own balance keeps paying for reactive txs (1.519 lREACT on 5 Dec, after the
   run). Whether the Omni system contract can draw on the reserves at `0x…fffFfF` is not verified. Until it is, count
   only the contract balance as runway.
