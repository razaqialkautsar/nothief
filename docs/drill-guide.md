# Drill guide: how a judge runs the drill

Status: OUTLINE only. Raka writes the narrative and the faucet steps. Aga supplies commands and technical steps
(`PRD.md` §10, M12, M13). Nothing here is tested yet. Do not publish until each step has been run by a person who is
not the author.

A drill uses real transactions on testnet. The issuer, attacker, and holder roles are played by the judge or the team.
No mainnet funds are involved.

## 1. Before you start

| Need | Detail | Status |
|---|---|---|
| Wallet | A testnet-only wallet. Never use a wallet that holds mainnet funds | Text ready |
| Base Sepolia ETH (chain ID 84532) | Use a faucet listed on the Base docs page: [Base network faucets](https://docs.base.org/base-chain/network-information/network-faucets). Each faucet limits claims, usually to one per 24 hours. Amounts differ between faucets and change over time, so check the faucet page before you claim | Source checked, amount not listed on purpose |
| Chain X test ETH (chain ID 11155111) | Ethereum Sepolia. Chain X is Ethereum Sepolia (SIFI track, decided 25 Nov). Unichain Sepolia is not used | Done (decision, `CONTEXT.md`) |
| Lasna test REACT (chain ID 5318007) | Reactive faucet: send Sepolia ETH to `0x9b9BB25f1A81078C544C829c5EB7822d747Cf434`. At most 5 ETH per tx, larger amounts are lost. The team's own run: 0.012 Sepolia ETH gave 1.2 lREACT (`docs/gates.md`) | Team tested |
| Network settings | Chain IDs: Base Sepolia 84532, Ethereum Sepolia 11155111, Reactive Lasna 5318007. RPC: each person uses their own provider key from `.env`, never a shared key | Chain IDs done. RPC: TODO (Aga, `.env.example`) |
| Contract addresses | From `deployments/`. **Base Sepolia:** `AlarmExecutor` `0xb8D1086b581d118981e25A6AeA2d98542f3B23fE`, `DemoOFT` `0x8001E313bc10119856AbF33701574cd79800f810`, DemoOFT/USDC pool `0x467FfbF78682C91289FF152Ff776e732b115b59B`. **Ethereum Sepolia:** `DemoOFT` `0x8001E313bc10119856AbF33701574cd79800f810`, `BaselineReporter` `0xa8d533CC18c07663c385b7FBbe64D82b86D7d7AD`, `AttackerPeer` (drill only) `0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9`. **Lasna:** `AlarmReactive` `0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9` (same address as `AttackerPeer` on Ethereum Sepolia, a different contract on a different chain). Gate-only contracts (`AlarmProbe`, `G1Receiver`, `G1Reactive`) are listed in `docs/gates.md` and are not part of the drill | Done (Razaqi, 5 Dec 2026, checked against `deployments/`) |

## 2. Run the drill with your own keys (manual path)

The self-serve version (M13, `DrillFactory` and a "deploy my token" button) was cut for the submission on 5 Dec 2026
(`PRD.md` §6.1). This is the manual path with the existing Foundry scripts, scenario (b). Your own tokens and pool use
the team's `AlarmReactive` and `AlarmExecutor` above.

Status: written by Razaqi on 5 Dec 2026 from the scripts and the contract code. Each script has been used by the team
(G2, G6, Run 3 in `docs/gates.md`). **Nobody outside the team has run the whole sequence yet.**

Setup: `cd contracts`, then `source ../.env`. `PRIVATE_KEY` must be a testnet-only key. Ethereum Sepolia needs
`--skip-simulation` on every `--broadcast` (README, "Ethereum Sepolia gas"). Below, `$BASE` and `$ETH` stand for
`--rpc-url $BASE_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast` and
`--rpc-url $ETH_SEPOLIA_RPC_URL --private-key $PRIVATE_KEY --broadcast --skip-simulation`.

| # | Step | Command | Why this order |
|---|---|---|---|
| 1 | Deploy your `DemoOFT` on both chains | `forge script script/DeployDemoOFT.s.sol $BASE` and the same with `$ETH` | You become owner and LayerZero delegate |
| 2 | Wire the peers both ways | Base: `LOCAL_OFT=<yours on Base> REMOTE_EID=40161 REMOTE_OFT=<yours on Sepolia> forge script script/WireDemoOFT.s.sol $BASE`. Sepolia: the mirror, with `REMOTE_EID=40245` and `$ETH` | `register` reverts if the peer for chain X is not set |
| 3 | Create a DemoOFT/USDC pool with **fee 3000** | Get USDC at the Circle faucet, then `DEMO_OFT=<yours on Base> DEMO_TOKENS=100000 USDC_TOKENS=10 forge script script/CreateDemoPool.s.sol --sig "run()" $BASE` | `AlarmExecutor` only uses the fee-3000 pool, and `register` reverts if it does not exist |
| 4 | Approve, then register | `cast send <yours on Base> "approve(address,uint256)" 0xb8D1086b581d118981e25A6AeA2d98542f3B23fE <amount>` then `cast send 0xb8D1086b581d118981e25A6AeA2d98542f3B23fE "register(address,uint32,uint16,uint16,uint8,uint256)" <yours on Base> 40161 10000 500 1 <floor> --value 0.001ether` (with your RPC and key) | **The allowance is the most that can be sold:** approve only what you want protected. Mode 1 is SecondCap; the floor is in the `ExitMath` unit (README, "`AlarmExecutor`") |
| 5 | Wait for the reactive tx on Lasna, then report the chain-X baseline | `cast send 0xa8d533CC18c07663c385b7FBbe64D82b86D7d7AD "report(address,uint32)" <yours on Sepolia> 40245` on Ethereum Sepolia | `AlarmReactive` listens for this baseline only after it has seen your `Registered` event |
| 6 | Set a fresh reference price | `DEMO_OFT=<yours on Base> SELL_TOKENS=10 forge script script/SwapDemoPool.s.sol --sig "run()" $BASE` | A price older than 1 hour is ignored and your floor is used instead |
| 7 | Comparison wallet | Send some of your Base tokens to a second address that does **not** register | It shows what happens without protection |
| 8 | Deploy the drill attacker on Ethereum Sepolia and point it at your Base token | `forge script script/DeployAttackerPeer.s.sol $ETH`, then `LOCAL_OFT=<attacker> REMOTE_EID=40245 REMOTE_OFT=<yours on Base> forge script script/WireDemoOFT.s.sol $ETH` | `AttackerPeer` is drill-only |
| 9 | **The hijack (drill):** on Base, point your token's chain-X peer at the attacker | `LOCAL_OFT=<yours on Base> REMOTE_EID=40161 REMOTE_OFT=<attacker> forge script script/WireDemoOFT.s.sol $BASE` | This `PeerSet` is the alarm |
| 10 | Fire the fake mint toward Base | `ATTACKER=<attacker> DST_EID=40245 AMOUNT_TOKENS=500000 forge script script/SendFakeMint.s.sol $ETH` | Its arrival (`OFTReceived`) confirms the attack and sells the rest |
| 11 | Restore the real peer, **before** you re-arm | Step 9 with `REMOTE_OFT=<yours on Sepolia>` | Restoring is also a change, so it raises an alarm. A holder who is armed at that moment is sold |
| 12 | Re-arm for another run | `cast send 0xb8D1086b581d118981e25A6AeA2d98542f3B23fE "updateSettings(address,uint16,uint16,uint8,uint256)" <yours on Base> 10000 500 1 <floor>` | After an exit a holder is `Done` until it calls `updateSettings` |

For the delegate drill, replace steps 9–10 with `cast send <yours on Base> "setDelegate(address)" <any other address>`
on Base, and restore it to your own address afterwards (step 11 applies the same way).

Check every tx with `bash scripts/check-tx.sh <base|eth|lasna> <hash>` from the repo root.

## 3. What you should see

- Your USDC balance increases and the tokens leave your wallet. The proceeds go only to your own address
  (executor invariant 1, `PRD.md` §8.2).
- A comparison wallet that did not register keeps its tokens.
- Latency numbers on the Latency screen come from timestamped runs.

## 4. If something fails

| Symptom | Check | Source |
|---|---|---|
| No callback | Contract may be in debt. Open the Health screen | `PRD.md` §9 |
| Exit failed | The price may have moved past your slippage cap. See Activity | `PRD.md` §7.5 F3 |

TODO: Aga adds failure cases found during the first outside test (Raka is the first outside tester, `PRD.md` §15).
