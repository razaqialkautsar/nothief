# Full-loop tx hashes

Evidence for the submission: origin event → reactive tx → callback → swap → USDC at the user (`PRD.md` §19).
**All transactions are testnet drills.** The team plays every role: token owner, attacker and holders. Nothing here
happened to a real token.

Every hash below was checked with `scripts/check-tx.sh` before it was added: status, block timestamp, and the decoded
events. A row without a hash says "no data yet".

## Contracts

| Contract | Chain | Address | Source |
|---|---|---|---|
| `AlarmReactive` (watches peers and delegates, requests callbacks) | Reactive Lasna (5318007) | [`0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9`](https://lasna.reactscan.net/address/0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9) | [Sourcify, exact match](https://repo.sourcify.dev/5318007/0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9) |
| `AlarmExecutor` (swaps holders' tokens to USDC into their own wallets; holds only an ETH deposit for callback fees, never holders' tokens) | Base Sepolia (84532) | [`0xb8D1086b581d118981e25A6AeA2d98542f3B23fE`](https://base-sepolia.blockscout.com/address/0xb8D1086b581d118981e25A6AeA2d98542f3B23fE) | [Sourcify, exact match](https://repo.sourcify.dev/84532/0xb8D1086b581d118981e25A6AeA2d98542f3B23fE) |
| `DemoOFT` (drill token, standard LayerZero V2 OFT) | Base Sepolia | [`0x8001E313bc10119856AbF33701574cd79800f810`](https://base-sepolia.blockscout.com/address/0x8001E313bc10119856AbF33701574cd79800f810) | |
| `DemoOFT` | Ethereum Sepolia (11155111) | [`0x8001E313bc10119856AbF33701574cd79800f810`](https://eth-sepolia.blockscout.com/address/0x8001E313bc10119856AbF33701574cd79800f810) | |
| DemoOFT/USDC pool, Uniswap v3, fee 0.3% | Base Sepolia | [`0x467FfbF78682C91289FF152Ff776e732b115b59B`](https://base-sepolia.blockscout.com/address/0x467FfbF78682C91289FF152Ff776e732b115b59B) | |
| `BaselineReporter` (publishes the chain-X baseline) | Ethereum Sepolia | [`0xa8d533CC18c07663c385b7FBbe64D82b86D7d7AD`](https://eth-sepolia.blockscout.com/address/0xa8d533CC18c07663c385b7FBbe64D82b86D7d7AD) | |
| `AttackerPeer` (**drill only**: plays the hijacker's fake peer) | Ethereum Sepolia | [`0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9`](https://eth-sepolia.blockscout.com/address/0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9) | |

`AlarmReactive` on Lasna and `AttackerPeer` on Ethereum Sepolia have the same address: one deployer wallet with the
same nonce on two chains. They are different contracts. Always read the chain column.

## How to check a loop yourself

```sh
bash scripts/check-tx.sh base  <origin or callback hash>
bash scripts/check-tx.sh lasna <reactive tx hash>
```

- The reactive tx emits `CallbackRequested(..., originTxHash)`: that field is the hash of the origin event's tx, so it
  ties the reactive tx to the hijack.
- The callback tx on Base goes through the Reactive callback proxy `0x476F44b11F5C942c58f4c8E3d0300E5710743585` and
  emits `AlarmReceived` (or `ConfirmReceived`), one `ExitExecuted` per holder sold, and `Progress` or `ExitCompleted`.
- `ExitExecuted(token, user, phase, step, amountIn, amountOut, minOut)` and the USDC `Transfer` to `user` in the same
  tx show the proceeds going to the holder's own wallet.
- Latency is the difference between block timestamps (`scripts/latency.sh`), never block counts.

## Scenario (b): peer swapped on Base (the GriffinAI pattern)

The owner key of the Base token points the chain-X peer at a fake peer, which then mints fake tokens on Base.
Run 3 on 5 Dec 2026: one holder (a team wallet) with 100 DEMO, portion 50%, mode `AnyPrice` (so `minOut` was 0: price
protection was not exercised in this run). Full table with setup txs, gas and findings: [`gates.md`](gates.md), Run 3.

| Step | Chain | Tx | Block timestamp | Key events |
|---|---|---|---|---|
| Origin: `DemoOFT.setPeer(40161, AttackerPeer)` | Base Sepolia | [`0x04b98c2e…ef29`](https://base-sepolia.blockscout.com/tx/0x04b98c2e02a1d9dabcf5a4e5707ef27d73025c63307ebf52e2145c08e154ef29) | 1796451227 | `PeerSet` |
| Reactive tx: alarm, S2 armed, callback requested | Lasna | [`0xec644b01…e10f`](https://lasna.reactscan.net/tx/0xec644b0162db05a447c86dc59418f4760441dfb97dc2c450e7ec76a30d80e10f) | 1796451227 | `Alarm` (reason 1), `S2Armed`, `CallbackRequested` (`originTxHash` = the hijack) |
| Callback `onAlarm`: 50 DEMO → 0.004864 USDC to the holder | Base Sepolia | [`0x13ece33a…48e6`](https://base-sepolia.blockscout.com/tx/0x13ece33ae57fcaa9590e82f2096a1927624d1024c7a8758d187143a11c3548e6) | 1796451229 | `AlarmReceived`, `Swap` (recipient = holder), `ExitExecuted`, `ExitCompleted` |
| Fake mint sent by the drill attacker | Ethereum Sepolia | [`0xb0cc468a…f65e`](https://eth-sepolia.blockscout.com/tx/0xb0cc468a5fc0147b3c3af97b11a2c209205c8b239845a80807de65fa4848f65e) | 1796451348 | `FakeMintSent` (500,000 DEMO) |
| Fake mint arrives (S2 origin) | Base Sepolia | [`0x4475e1c1…9810`](https://base-sepolia.blockscout.com/tx/0x4475e1c15f4056fe89f832d7c870a0c64c149d46d45a7934fbe327c25aab9810) | 1796451421 | `OFTReceived` (srcEid 40161) |
| Reactive tx: S2 confirmed, callback requested | Lasna | [`0x9c54ddc7…a106`](https://lasna.reactscan.net/tx/0x9c54ddc70e8c2009117fac2ef3092c4c3ff4e01770c548f6b8ee1d6a8184a106) | 1796451420 | `S2Confirmed`, `CallbackRequested` (`originTxHash` = the `OFTReceived` tx) |
| Callback `onConfirm`: the other 50 DEMO → 0.004859 USDC to the holder | Base Sepolia | [`0xb388e971…df55`](https://base-sepolia.blockscout.com/tx/0xb388e971617c90a106655abe81b6762d0454754f5c83779bc64f9ffeb18adf55) | 1796451422 | `ConfirmReceived`, `Swap` (recipient = holder), `ExitExecuted`, `ExitCompleted` |

Measured from Base block timestamps (n = 1 each): hijack → first sale **2 s**; fake tokens minted → second sale
**1 s**. Half of the position was sold 192 s before the fake tokens existed on Base.

## Scenario (a): peer swapped on chain X

The cause is on Ethereum Sepolia and the exit is on Base: cross-chain end to end. In this drill the team also bridges
the fake tokens to Base itself; there is no natural arbitrage on testnet.

| Step | Chain | Tx | Block timestamp | Key events |
|---|---|---|---|---|
| Origin: chain-X `DemoOFT.setPeer(40245, <fake peer on Base>)` | Ethereum Sepolia | no data yet | | `PeerSet` |
| Reactive tx: alarm, callback requested | Lasna | no data yet | | `Alarm`, `CallbackRequested` |
| Callback `onAlarm`: holders sold to USDC on Base | Base Sepolia | no data yet | | `ExitExecuted`, `ExitCompleted` |

## Delegate change (the signal seen in The Sandbox incident)

Only the signal is replicated: the owner sets a new LayerZero delegate. The Sandbox's `approveAndCall` bug is not.

Drill run on 5 Dec 2026 by Aga on Base Sepolia, with two registered wallets, `0x0BbF…160C` and
`0x8e7F…A26D`. Timestamps are Unix seconds. Every hash was checked with `scripts/check-tx.sh`.

| Step | Chain | Tx | Block timestamp | Key events |
|---|---|---|---|---|
| Origin: `DemoOFT.setDelegate(0x3a0a…789d)`; EndpointV2 emits `DelegateSet` | Base Sepolia | [`0xa8605ac5…70e3`](https://base-sepolia.blockscout.com/tx/0xa8605ac56be4dddc6da8aa0c3595879b706f54226bc5430db579dae0a8bf70e3) | 1796469645 | `DelegateSet` |
| Reactive tx: alarm (reason 3, delegate on Base), callback requested | Lasna | [`0x2597a61e…776b`](https://lasna.reactscan.net/tx/0x2597a61e922fb9b8dc6774b441c69764c1a0f5a3d5866120879fa3e8e010776b) | 1796469645 | `Alarm`, `CallbackRequested` (`originTxHash` = origin above) |
| Callback `onAlarm`: both holders sold to USDC in their own wallets | Base Sepolia | [`0x330f3952…574d`](https://base-sepolia.blockscout.com/tx/0x330f39524f867c59a0f7e22b28e7e7cda67489f2684f754ef5a8fe2dc798574d) | 1796469647 | `AlarmReceived`, 2× `ExitExecuted` (100 DEMO → 9,703 and 9,684 USDC units, minOut 0 and 9,253), `ExitCompleted` |

Origin to callback: 2 s (block timestamps, n = 1).

The owner then set the delegate back, which is also a change from the baseline:

| Step | Chain | Tx | Block timestamp | Key events |
|---|---|---|---|---|
| Origin: `DemoOFT.setDelegate(0x0BbF…160C)` | Base Sepolia | [`0x4eeb847f…7d4e`](https://base-sepolia.blockscout.com/tx/0x4eeb847fda2638a0ea4d56759719f3f61c40164b20fd6fa747b53729c3b07d4e) | 1796470034 | `DelegateSet` |
| Reactive tx: alarm, callback requested | Lasna | [`0x883890f6…b625`](https://lasna.reactscan.net/tx/0x883890f68fd59813783d27d31acddf87c6c575dc90dd44e77464a391222db625) | 1796470033 | `Alarm`, `CallbackRequested` |
| Callback `onAlarm`: nothing left to sell | Base Sepolia | [`0x146b4db0…7656`](https://base-sepolia.blockscout.com/tx/0x146b4db08f1a88c7dd3bf6bee33629a75f7c24e308137214e8a5ee5d32117656) | 1796470035 | `AlarmReceived`, `ExitCompleted`, no `ExitExecuted` |

The Lasna block of the restore is stamped 1 s before its origin block: Lasna and Base clocks are not aligned to the
second.

## Not yet recorded

- Latency with p50 and p95: only n = 1 per step so far (scenario (b) above). Earlier gate runs with `AlarmProbe` are
  in [`gates.md`](gates.md); they did not swap anything.
- Unregistered comparison wallet next to a protected one: no data yet.
- False alarm (same peer set again) and re-entry with `updateSettings`: no data yet.
