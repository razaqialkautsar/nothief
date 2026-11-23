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
| Base Sepolia ETH (chain ID 84532) | Faucet link and amount | TODO: verify the faucet before listing it |
| Chain X test ETH | Chain X is decided at G2 (Unichain Sepolia 1301 or Ethereum Sepolia 11155111) | TODO after G2 |
| Network settings | Chain IDs and RPC for Base Sepolia and chain X | TODO: from `deployments/` |
| Contract addresses | Executor, reactive contract, demo token | TODO: from `deployments/` |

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
