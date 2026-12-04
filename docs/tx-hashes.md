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

| Step | Chain | Tx | Block timestamp | Key events |
|---|---|---|---|---|
| Origin: `DemoOFT.setPeer(40161, AttackerPeer)` | Base Sepolia | no data yet | | `PeerSet` |
| Reactive tx: alarm, S2 armed, callback requested | Lasna | no data yet | | `Alarm`, `S2Armed`, `CallbackRequested` |
| Callback `onAlarm`: holders' portion sold to USDC | Base Sepolia | no data yet | | `ExitExecuted`, `ExitCompleted` |
| Fake mint arrives (S2 origin) | Base Sepolia | no data yet | | `OFTReceived` |
| Reactive tx: S2 confirmed, callback requested | Lasna | no data yet | | `S2Confirmed`, `CallbackRequested` |
| Callback `onConfirm`: the rest sold to USDC | Base Sepolia | no data yet | | `ExitExecuted`, `ExitCompleted` |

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

| Step | Chain | Tx | Block timestamp | Key events |
|---|---|---|---|---|
| Origin: `DemoOFT.setDelegate(<new address>)`; EndpointV2 emits `DelegateSet` | Base Sepolia or Ethereum Sepolia | no data yet | | `DelegateSet` |
| Reactive tx: alarm, callback requested | Lasna | no data yet | | `Alarm`, `CallbackRequested` |
| Callback `onAlarm`: holders sold to USDC | Base Sepolia | no data yet | | `ExitExecuted`, `ExitCompleted` |

## Not yet recorded

- Latency (p50, p95, n) for these contracts: no data yet. Earlier gate runs with `AlarmProbe` are in
  [`gates.md`](gates.md); they did not swap anything.
- Unregistered comparison wallet next to a protected one: no data yet.
- False alarm (same peer set again) and re-entry with `updateSettings`: no data yet.
