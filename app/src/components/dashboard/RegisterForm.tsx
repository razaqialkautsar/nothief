"use client";

import { useQuery } from "@tanstack/react-query";
import { useId, useState } from "react";
import { type Address, type PublicClient, erc20Abi, formatEther, formatUnits, isAddress, parseEther, parseUnits } from "viem";
import { useConnection, usePublicClient, useReadContract } from "wagmi";
import { alarmExecutorAbi, alarmReactiveAbi, baselineReporterAbi } from "@/config/abis";
import { LZ_ENDPOINT_V2, baseSepolia, ethereumSepolia, lasna } from "@/config/chains";
import { BPS, CONTRACTS, EID_BASE, EID_X, FAILURE_MODES } from "@/config/protocol";
import { isSingleDvn, minDistinctDvns, readDvnConfig } from "@/lib/dvn";
import { addressUrl, shortHex } from "@/lib/explorer";
import { percentToBps, priceToUsdc, shortDecimal, usdcToPrice } from "@/lib/price";
import { useTokenState } from "@/lib/useTokenState";
import { useTx } from "@/lib/useTx";
import { SourceLink } from "./SourceLink";
import { TxStatus } from "./TxStatus";
import { Button, Facts, Field, Notice, Panel, ReadError, Reading, inputClass } from "./ui";

/**
 * Registration (PRD.md F1, §9 Register): read the token on-chain, choose settings, approve, register, then send the
 * chain-X baseline. Every check the contract makes is read first, so the user sees why a step is blocked.
 */
export function RegisterForm() {
  const id = useId();
  const { address: user, chain } = useConnection();
  const executor = CONTRACTS.alarmExecutor;

  const [tokenInput, setTokenInput] = useState<string>(CONTRACTS.demoOftBase ?? "");
  const token = isAddress(tokenInput) ? (tokenInput as Address) : null;
  const t = useTokenState(token, user);

  const [portion, setPortion] = useState("100");
  const [slippage, setSlippage] = useState("20");
  const [mode, setMode] = useState<number>(1);
  const [floor, setFloor] = useState("");
  const [deposit, setDeposit] = useState("0");
  const [approval, setApproval] = useState<"balance" | "custom">("custom");
  const [customApproval, setCustomApproval] = useState("");

  const portionBps = percentToBps(portion, 1, BPS);
  const slippageBps = percentToBps(slippage, 0, BPS);
  const anyPrice = mode === 2;

  let floorPrice: bigint | null = null;
  let floorError: string | null = null;
  if (t.decimals !== undefined && floor.trim() !== "") {
    try {
      floorPrice = usdcToPrice(floor.trim(), t.decimals);
    } catch {
      floorError = "Enter a number, for example 0.00009.";
    }
  }
  if (!anyPrice && floorPrice === BigInt(0)) floorError = "A floor of zero means selling at any price. Pick Any price for that.";
  if (!anyPrice && floor.trim() === "") floorError = null;
  const floorReady = anyPrice ? floorPrice !== null || floor.trim() === "" : floorPrice !== null && floorPrice > BigInt(0);

  let depositWei: bigint | null = null;
  try {
    depositWei = parseEther(deposit.trim() === "" ? "0" : deposit.trim());
  } catch {
    depositWei = null;
  }

  let approveAmount: bigint | undefined = t.balance;
  if (approval === "custom") {
    try {
      approveAmount = t.decimals !== undefined && customApproval.trim() ? parseUnits(customApproval.trim(), t.decimals) : undefined;
    } catch {
      approveAmount = undefined;
    }
  }

  const position = useReadContract({
    chainId: baseSepolia.id,
    address: executor ?? undefined,
    abi: alarmExecutorAbi,
    functionName: "positions",
    args: token && user ? [token, user] : undefined,
    query: { enabled: Boolean(executor && token && user) },
  });
  const registered = position.data ? position.data[3] !== 0 : false;

  const approveTx = useTx();
  const registerTx = useTx();
  const reportTx = useTx();

  const wrongNetwork = Boolean(user && !chain);
  const canWrite = Boolean(executor && user && !wrongNetwork && token && t.isOft);
  const sym = t.symbol ?? "tokens";

  async function approve() {
    if (!token || !executor || approveAmount === undefined) return;
    await approveTx.send(baseSepolia.id, {
      address: token,
      abi: erc20Abi,
      functionName: "approve",
      args: [executor, approveAmount],
    });
    void t.reads.refetch();
  }

  async function register() {
    if (!token || !executor || portionBps === null || slippageBps === null || depositWei === null) return;
    await registerTx.send(baseSepolia.id, {
      address: executor,
      abi: alarmExecutorAbi,
      functionName: "register",
      args: [token, EID_X, portionBps, slippageBps, mode, floorPrice ?? BigInt(0)],
      value: depositWei,
    });
    void position.refetch();
  }

  async function report() {
    if (!t.tokenX || !CONTRACTS.baselineReporter) return;
    await reportTx.send(ethereumSepolia.id, {
      address: CONTRACTS.baselineReporter,
      abi: baselineReporterAbi,
      functionName: "report",
      args: [t.tokenX, EID_BASE],
    });
  }

  const blockers: string[] = [];
  if (!executor) blockers.push("AlarmExecutor is not deployed yet (no address in deployments/base-sepolia.json).");
  if (!user) blockers.push("Connect a wallet.");
  if (wrongNetwork) blockers.push("Switch your wallet to a testnet listed above.");
  if (token && t.reads.isSuccess && !t.isOft) blockers.push("This address is not a LayerZero OFT on Base Sepolia.");
  if (t.endpointOk === false) blockers.push("The token uses another LayerZero endpoint. The executor rejects it.");
  if (t.peerX && /^0x0+$/.test(t.peerX)) blockers.push(`The token has no peer for Ethereum Sepolia (EID ${EID_X}).`);
  if (t.balance === BigInt(0)) blockers.push(`Your wallet holds no ${sym}. The executor rejects an empty registration.`);
  if (token && t.isOft && !t.pool) blockers.push("No DemoOFT/USDC pool is known for this token, so there is no exit route.");

  return (
    <div className="grid gap-8 xl:grid-cols-[minmax(0,1fr)_400px]">
      <div className="flex flex-col gap-8">
        <Panel title="Token" id={`${id}-token`} description="A LayerZero V2 OFT on Base Sepolia. The drill token is filled in.">
          <div className="flex flex-col gap-6">
            <Field
              label="Token address on Base Sepolia"
              htmlFor={`${id}-addr`}
              error={tokenInput && !token ? "Not an address." : null}
              hint={
                CONTRACTS.demoOftBase && token?.toLowerCase() === CONTRACTS.demoOftBase.toLowerCase()
                  ? "DemoOFT: the team's drill token, a standard OFT."
                  : undefined
              }
            >
              <input
                id={`${id}-addr`}
                value={tokenInput}
                onChange={(e) => setTokenInput(e.target.value.trim())}
                spellCheck={false}
                autoComplete="off"
                className={`${inputClass} font-mono`}
                placeholder="0x…"
              />
            </Field>

            {token ? <TokenFacts token={token} t={t} /> : null}
            {token && t.isOft ? <DvnWarning token={token} /> : null}
          </div>
        </Panel>

        <Panel title="Settings" id={`${id}-settings`} description="What gets sold, how hard the exit tries, and the lowest price you accept.">
          <div className="grid gap-6 md:grid-cols-2">
            <Field
              label="Portion sold on alarm (%)"
              htmlFor={`${id}-portion`}
              error={portionBps === null ? "Between 0.01 and 100." : null}
              hint={
                portionBps !== null && portionBps < BPS
                  ? "The remainder is sold automatically only if a mass mint is confirmed (S2)."
                  : "Everything is sold on the first alarm."
              }
            >
              <input id={`${id}-portion`} inputMode="decimal" value={portion} onChange={(e) => setPortion(e.target.value)} className={inputClass} />
            </Field>

            <Field
              label="Slippage (%)"
              htmlFor={`${id}-slip`}
              error={slippageBps === null ? "Between 0 and 100." : null}
              hint="Accepted loss against the reference price from the pool."
            >
              <input id={`${id}-slip`} inputMode="decimal" value={slippage} onChange={(e) => setSlippage(e.target.value)} className={inputClass} />
            </Field>

            <fieldset className="flex flex-col gap-3 md:col-span-2">
              <legend className="mb-3 text-sm font-medium">If the first sell fails</legend>
              <div className="grid gap-3 md:grid-cols-3">
                {FAILURE_MODES.map((m) => (
                  <label
                    key={m.value}
                    className={`flex cursor-pointer flex-col gap-1.5 rounded-[10px] border p-4 transition-colors ${
                      mode === m.value ? "border-alarm" : "border-paper/25 hover:border-paper/50"
                    }`}
                  >
                    <span className="flex items-center gap-2.5 font-semibold">
                      <input
                        type="radio"
                        name={`${id}-mode`}
                        value={m.value}
                        checked={mode === m.value}
                        onChange={() => setMode(m.value)}
                        className="accent-alarm"
                      />
                      {m.label}
                    </span>
                    <span className="text-sm leading-relaxed text-paper/70">{m.detail}</span>
                  </label>
                ))}
              </div>
            </fieldset>

            <Field
              label={`Floor price (USDC per ${sym})${anyPrice ? ", optional" : ""}`}
              htmlFor={`${id}-floor`}
              error={floorError}
              hint={
                t.price !== undefined && t.decimals !== undefined ? (
                  <>
                    Used when the pool price is older than 1 hour. Pool price now:{" "}
                    <SourceLink href={t.pool ? addressUrl(baseSepolia.id, t.pool) : null}>
                      {shortDecimal(priceToUsdc(t.price, t.decimals))} USDC
                    </SourceLink>
                    .
                  </>
                ) : (
                  "Used when the pool price is older than 1 hour."
                )
              }
            >
              <input id={`${id}-floor`} inputMode="decimal" value={floor} onChange={(e) => setFloor(e.target.value)} placeholder="0.00009" className={inputClass} />
            </Field>

            <Field
              label="Protection deposit (ETH)"
              htmlFor={`${id}-deposit`}
              error={depositWei === null ? "Enter an amount in ETH." : null}
              hint="Optional. Stays in the executor to pay callback fees. Not refundable."
            >
              <input id={`${id}-deposit`} inputMode="decimal" value={deposit} onChange={(e) => setDeposit(e.target.value)} className={inputClass} />
            </Field>
          </div>
        </Panel>
      </div>

      <aside className="flex flex-col gap-8 xl:sticky xl:top-8 xl:self-start">
        <Panel title="Sign" id={`${id}-sign`}>
          <div className="flex flex-col gap-6">
            {blockers.length > 0 ? (
              <Notice>
                <ul className="flex list-disc flex-col gap-1 pl-4">
                  {blockers.map((b) => (
                    <li key={b}>{b}</li>
                  ))}
                </ul>
              </Notice>
            ) : null}

            <Step n="1" title="Approve the executor">
              <div className="flex flex-col gap-2 text-sm">
                <label className="flex items-center gap-2.5">
                  <input type="radio" className="accent-alarm" checked={approval === "custom"} onChange={() => setApproval("custom")} />
                  An amount I choose
                </label>
                <label className="flex items-center gap-2.5">
                  <input type="radio" className="accent-alarm" checked={approval === "balance"} onChange={() => setApproval("balance")} />
                  My whole balance now
                  {t.balance !== undefined && t.decimals !== undefined ? (
                    <span className="text-paper/60">
                      ({shortDecimal(formatUnits(t.balance, t.decimals))} {sym})
                    </span>
                  ) : null}
                </label>
                {approval === "custom" ? (
                  <input
                    aria-label={`Approval amount in ${sym}`}
                    inputMode="decimal"
                    value={customApproval}
                    onChange={(e) => setCustomApproval(e.target.value)}
                    className={inputClass}
                  />
                ) : null}
                <p className="text-paper/60">
                  The executor can take at most this much, and only to swap it to USDC paid to you. It never takes more
                  than your balance at alarm time.
                </p>
                {approval === "balance" ? (
                  <p className="text-paper/60">
                    This approves your whole balance now. If you hold more than you want protected, use another amount.
                  </p>
                ) : (
                  <p className="text-paper/60">Enter how much you want protected. You can approve again later to change it.</p>
                )}
              </div>
              <Button disabled={!canWrite || approveAmount === undefined || approveTx.busy} onClick={approve} tone="paper">
                {approveTx.busy ? "Approving…" : "Approve"}
              </Button>
              <TxStatus state={approveTx.state} chainId={baseSepolia.id} done="Approved." />
            </Step>

            <Step n="2" title="Register">
              <Facts
                rows={[
                  ["Allowance", t.allowance !== undefined && t.decimals !== undefined ? `${shortDecimal(formatUnits(t.allowance, t.decimals))} ${sym}` : "—"],
                  ["Status", registered ? "Already registered" : executor ? "Not registered" : "—"],
                ]}
              />
              <Button
                disabled={
                  !canWrite ||
                  registered ||
                  blockers.length > 0 ||
                  !t.allowance ||
                  portionBps === null ||
                  slippageBps === null ||
                  !floorReady ||
                  depositWei === null ||
                  registerTx.busy
                }
                onClick={register}
              >
                {registerTx.busy ? "Registering…" : depositWei ? `Register and deposit ${formatEther(depositWei)} ETH` : "Register"}
              </Button>
              <TxStatus state={registerTx.state} chainId={baseSepolia.id} done="Registered. AlarmReactive records the Base baselines." />
            </Step>

            <Step n="3" title="Send the chain X baseline">
              <p className="text-sm leading-relaxed text-paper/70">
                On Ethereum Sepolia, <code>BaselineReporter</code> reads the twin token&apos;s peer and delegate and emits
                them for AlarmReactive. Needed once per token.
              </p>
              <XBaseline tokenX={t.tokenX} />
              <Button tone="quiet" disabled={!user || wrongNetwork || !t.tokenX || !CONTRACTS.baselineReporter || reportTx.busy} onClick={report}>
                {reportTx.busy ? "Reporting…" : "Report on Ethereum Sepolia"}
              </Button>
              <TxStatus state={reportTx.state} chainId={ethereumSepolia.id} done="Reported. AlarmReactive picks it up from Lasna." />
            </Step>
          </div>
        </Panel>
      </aside>
    </div>
  );
}

function Step({ n, title, children }: { n: string; title: string; children: React.ReactNode }) {
  return (
    <div className="flex flex-col gap-3 border-t border-paper/15 pt-5 first:border-t-0 first:pt-0">
      <h3 className="flex items-baseline gap-3 font-semibold">
        <span className="font-mono text-sm font-normal text-paper/60">{n}</span> {title}
      </h3>
      {children}
    </div>
  );
}

function TokenFacts({ token, t }: { token: Address; t: ReturnType<typeof useTokenState> }) {
  if (t.reads.isPending) return <Reading />;
  if (t.reads.isError) return <ReadError error={t.reads.error} />;
  if (!t.isOft) return null;
  const base = baseSepolia.id;
  return (
    <Facts
      rows={[
        ["Token", <SourceLink key="t" href={addressUrl(base, token)} mono>{`${t.symbol} · ${shortHex(token)}`}</SourceLink>],
        [
          "Your balance",
          t.balance !== undefined && t.decimals !== undefined ? `${shortDecimal(formatUnits(t.balance, t.decimals))} ${t.symbol}` : "Connect a wallet",
        ],
        [
          `Peer for EID ${EID_X}`,
          t.tokenX ? (
            <SourceLink key="p" href={addressUrl(ethereumSepolia.id, t.tokenX)} mono>
              {shortHex(t.tokenX)}
            </SourceLink>
          ) : (
            "—"
          ),
        ],
        [
          "Delegate",
          t.delegate ? (
            <SourceLink key="d" href={addressUrl(base, t.delegate)} mono>
              {shortHex(t.delegate)}
            </SourceLink>
          ) : (
            "—"
          ),
        ],
        [
          "Endpoint",
          t.endpoint ? (
            <span key="e">
              <SourceLink href={addressUrl(base, t.endpoint)} mono>
                {shortHex(t.endpoint)}
              </SourceLink>
              {t.endpointOk ? null : <span className="ml-2 text-alarm">not EndpointV2 {shortHex(LZ_ENDPOINT_V2)}</span>}
            </span>
          ) : (
            "—"
          ),
        ],
      ]}
    />
  );
}

/** M10: read-only DVN check for messages from chain X into this token. */
function DvnWarning({ token }: { token: Address }) {
  const client = usePublicClient({ chainId: baseSepolia.id });
  const dvn = useQuery({
    queryKey: ["dvn", token, EID_X],
    enabled: Boolean(client),
    staleTime: 60_000,
    // Chain-typed client; readDvnConfig only calls readContract.
    queryFn: () => readDvnConfig(client! as unknown as PublicClient, LZ_ENDPOINT_V2, token, EID_X),
  });

  if (dvn.isPending) return <Reading what="Reading the DVN config…" />;
  if (dvn.isError) return <ReadError error={dvn.error} />;
  const min = minDistinctDvns(dvn.data.config);
  const libLink = (
    <SourceLink href={addressUrl(baseSepolia.id, dvn.data.library)} mono>
      {shortHex(dvn.data.library)}
    </SourceLink>
  );

  if (min === 0) {
    return <Notice>No DVN is configured for messages from EID {EID_X} (receive library {libLink}). No message can be verified.</Notice>;
  }
  if (isSingleDvn(dvn.data.config)) {
    return (
      <Notice tone="alarm">
        One DVN alone can verify messages from Ethereum Sepolia into this token (1-of-1, receive library {libLink}). If
        that DVN is compromised, fake mints need no peer or delegate change, and nothief does not catch that pattern.
      </Notice>
    );
  }
  return (
    <Notice tone="ok">
      At least {min} different DVNs must sign each message from EID {EID_X} (receive library {libLink}
      {dvn.data.libraryIsDefault ? ", default" : ""}).
    </Notice>
  );
}

/** Whether AlarmReactive already holds a chain-X peer baseline for this token. */
function XBaseline({ tokenX }: { tokenX: Address | undefined }) {
  const reactive = CONTRACTS.alarmReactive;
  const read = useReadContract({
    chainId: lasna.id,
    address: reactive ?? undefined,
    abi: alarmReactiveAbi,
    functionName: "peerBaseline",
    args: tokenX ? [BigInt(ethereumSepolia.id), tokenX, EID_BASE] : undefined,
    query: { enabled: Boolean(reactive && tokenX) },
  });
  if (!reactive || !tokenX) return null;
  if (read.isPending) return <Reading what="Reading AlarmReactive…" />;
  if (read.isError) return <ReadError error={read.error} />;
  return (
    <p className="text-sm">
      {read.data[1] ? "AlarmReactive already holds this baseline." : "AlarmReactive has no chain X baseline for this token yet."}{" "}
      <SourceLink href={addressUrl(lasna.id, reactive)}>Read on Lasna</SourceLink>
    </p>
  );
}
