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
| Contract addresses | From `deployments/`. Base Sepolia: `DemoOFT` `0x8001E313bc10119856AbF33701574cd79800f810`, `AlarmProbe` `0x4D9717Bb909Fa8eAd509a6a5d58580cDe4a3e7Bb`, `G1Receiver` `0xb5d279B63f40c3E0e24B53F058564658CFd90414`. Ethereum Sepolia: `DemoOFT` `0x8001E313bc10119856AbF33701574cd79800f810`, `AttackerPeer` `0xd38884EE5a46E17Ec5861CE1fE9923d0398c98c9`, `BaselineReporter` `0xa8d533CC18c07663c385b7FBbe64D82b86D7d7AD`. Lasna: `AlarmReactive` `0xF9c3497723FC30980E975f6B4e39DBc5B490e209`. `AlarmExecutor` is not in `deployments/` yet | Partly done. Executor: TODO (Razaqi) |

## 2. Run the drill (self-serve, M13)

Steps and commands come from Aga. Placeholders only:

1. Open the dashboard and connect to Base Sepolia. TODO: URL.
2. Deploy your demo token from the Drill screen. TODO: command or button.
3. Register the token with a small protection deposit. TODO: values.
4. Trigger the peer change (or delegate change) from your wallet. TODO.
5. Watch the loop: origin event, reactive tx, callback, USDC in your wallet. TODO: how to read each tx hash.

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
