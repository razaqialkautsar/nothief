"use client";

import { useId, useState } from "react";
import { erc20Abi, formatUnits, parseUnits } from "viem";
import { useConnection } from "wagmi";
import { swapRouter02Abi } from "@/config/abis";
import { baseSepolia } from "@/config/chains";
import { CONTRACTS, POOL_FEE, SWAP_ROUTER_02, USDC, USDC_DECIMALS } from "@/config/protocol";
import { addressUrl, shortHex } from "@/lib/explorer";
import { minTokensOut, percentToBps, priceToUsdc, shortDecimal } from "@/lib/price";
import { useTokenState } from "@/lib/useTokenState";
import { useTx } from "@/lib/useTx";
import { SourceLink } from "./SourceLink";
import { TxStatus } from "./TxStatus";
import { Button, Empty, Facts, Field, Notice, Panel, ReadError, Reading, inputClass } from "./ui";

/**
 * Re-enter (PRD.md F5, §9): buy the token back with USDC after a false alarm, from the user's own wallet, through the
 * same Uniswap v3 pool the exit used. The minimum output comes from the pool price read now, minus the slippage.
 */
export function ReenterPanel() {
  const id = useId();
  const { address: user, chain } = useConnection();
  const token = CONTRACTS.demoOftBase;
  const t = useTokenState(token, user);

  const [amount, setAmount] = useState("");
  const [slippage, setSlippage] = useState("2");
  const approveTx = useTx();
  const swapTx = useTx();

  if (!token || !CONTRACTS.demoPool) return <Empty>No token with a USDC pool is in deployments/base-sepolia.json.</Empty>;
  if (!user) return <Empty>Connect a wallet to buy back with your USDC.</Empty>;
  if (t.reads.isPending) return <Reading />;
  if (t.reads.isError) return <ReadError error={t.reads.error} />;

  let usdcIn: bigint | null = null;
  try {
    usdcIn = amount.trim() ? parseUnits(amount.trim(), USDC_DECIMALS) : null;
  } catch {
    usdcIn = null;
  }
  const slippageBps = percentToBps(slippage, 0, 5_000);
  const dec = t.decimals ?? 18;
  const minOut = usdcIn && t.price && slippageBps !== null ? minTokensOut(usdcIn, t.price, slippageBps) : null;
  const tooMuch = usdcIn !== null && t.usdcBalance !== undefined && usdcIn > t.usdcBalance;
  const needsApproval = usdcIn !== null && (t.usdcAllowanceRouter ?? BigInt(0)) < usdcIn;
  const ready = Boolean(chain && usdcIn && usdcIn > BigInt(0) && !tooMuch && minOut && minOut > BigInt(0));

  async function approve() {
    if (!usdcIn) return;
    await approveTx.send(baseSepolia.id, { address: USDC, abi: erc20Abi, functionName: "approve", args: [SWAP_ROUTER_02, usdcIn] });
    void t.reads.refetch();
  }

  async function swap() {
    if (!usdcIn || !minOut || !user || !token) return;
    await swapTx.send(baseSepolia.id, {
      address: SWAP_ROUTER_02,
      abi: swapRouter02Abi,
      functionName: "exactInputSingle",
      args: [
        {
          tokenIn: USDC,
          tokenOut: token,
          fee: POOL_FEE,
          recipient: user,
          amountIn: usdcIn,
          amountOutMinimum: minOut,
          sqrtPriceLimitX96: BigInt(0),
        },
      ],
    });
    void t.reads.refetch();
  }

  return (
    <div className="grid gap-8 lg:grid-cols-[minmax(0,1fr)_minmax(0,1fr)]">
      <Panel title={`USDC → ${t.symbol ?? "token"}`} id={`${id}-swap`}>
        <div className="flex flex-col gap-6">
          <Field
            label="USDC to spend"
            htmlFor={`${id}-amount`}
            error={tooMuch ? "More than your USDC balance." : amount && usdcIn === null ? "Enter an amount." : null}
            hint={t.usdcBalance !== undefined ? `Balance: ${formatUnits(t.usdcBalance, USDC_DECIMALS)} USDC` : undefined}
          >
            <div className="flex gap-2">
              <input id={`${id}-amount`} inputMode="decimal" value={amount} onChange={(e) => setAmount(e.target.value)} placeholder="0.00" className={inputClass} />
              {t.usdcBalance ? (
                <Button tone="quiet" size="sm" onClick={() => setAmount(formatUnits(t.usdcBalance!, USDC_DECIMALS))}>
                  Max
                </Button>
              ) : null}
            </div>
          </Field>
          <Field label="Slippage (%)" htmlFor={`${id}-slip`} error={slippageBps === null ? "Between 0 and 50." : null}>
            <input id={`${id}-slip`} inputMode="decimal" value={slippage} onChange={(e) => setSlippage(e.target.value)} className={inputClass} />
          </Field>

          <Facts
            rows={[
              [
                "Pool price now",
                t.price !== undefined ? (
                  <SourceLink key="p" href={addressUrl(baseSepolia.id, CONTRACTS.demoPool)}>
                    {shortDecimal(priceToUsdc(t.price, dec))} USDC per {t.symbol}
                  </SourceLink>
                ) : (
                  "—"
                ),
              ],
              ["You receive at least", minOut ? `${shortDecimal(formatUnits(minOut, dec))} ${t.symbol}` : "—"],
              ["Paid to", <span key="u" className="font-mono">{shortHex(user)} (your wallet)</span>],
            ]}
          />

          {!chain ? <Notice>Switch your wallet to Base Sepolia.</Notice> : null}

          <div className="flex flex-col gap-3">
            {needsApproval ? (
              <>
                <Button tone="paper" disabled={!ready || approveTx.busy} onClick={approve}>
                  {approveTx.busy ? "Approving…" : "Approve USDC"}
                </Button>
                <TxStatus state={approveTx.state} chainId={baseSepolia.id} done="Approved." />
              </>
            ) : null}
            <Button disabled={!ready || needsApproval || swapTx.busy} onClick={swap}>
              {swapTx.busy ? "Buying back…" : `Buy back ${t.symbol ?? ""}`}
            </Button>
            <TxStatus state={swapTx.state} chainId={baseSepolia.id} done="Done. The tokens are in your wallet." />
          </div>
        </div>
      </Panel>

      <div className="flex flex-col gap-4 text-[15px] leading-relaxed text-paper/80">
        <h2 className="font-display text-2xl text-paper">When to use this</h2>
        <p>
          An alarm fires on any change from the baseline, including a change the team made on purpose. If an exit sold
          your tokens and the change turns out to be safe, buy them back here.
        </p>
        <p>
          The swap runs from your wallet straight into the Uniswap v3 pool{" "}
          <SourceLink href={addressUrl(baseSepolia.id, CONTRACTS.demoPool)} mono>
            {shortHex(CONTRACTS.demoPool)}
          </SourceLink>{" "}
          through SwapRouter02. nothief contracts are not involved and take no fee.
        </p>
        <p>
          To be protected again after buying back, check{" "}
          <a href="/dashboard/protection" className="font-semibold text-alarm underline underline-offset-4">
            My protection
          </a>
          : the position needs to be re-armed.
        </p>
      </div>
    </div>
  );
}
