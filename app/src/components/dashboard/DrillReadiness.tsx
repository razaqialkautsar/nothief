"use client";

import { useQuery } from "@tanstack/react-query";
import Link from "next/link";
import type { ReactNode } from "react";
import { type Address, type PublicClient, erc20Abi, formatEther, zeroAddress } from "viem";
import { useBalance, useReadContracts } from "wagmi";
import { alarmExecutorAbi, alarmReactiveAbi } from "@/config/abis";
import { CALLBACK_PROXY, REACTIVE_SYSTEM_CONTRACT, baseSepolia, lasna } from "@/config/chains";
import { payerAbi } from "@/config/health";
import { ALARM_EXECUTOR_FROM_BLOCK, BASE_LOG_RANGE, CONTRACTS, EID_X } from "@/config/protocol";
import { addressUrl, shortHex } from "@/lib/explorer";
import { baseLogs } from "@/lib/baseLogs";
import { getLogsChunked } from "@/lib/logs";
import { useTokenState } from "@/lib/useTokenState";
import { SourceLink } from "./SourceLink";
import { Empty, Lamp, Notice, Panel, ReadError, Reading } from "./ui";

/** `ok`: ready. `todo`: not yet. `seen`: the trust setting no longer matches its baseline, a hijack is in effect. */
type State = "ok" | "todo" | "seen";
type Check = { id: string; title: string; state: State; detail: ReactNode };

const REGISTERED = alarmExecutorAbi.filter((i) => i.type === "event" && i.name === "Registered");
const ZERO_WORD = `0x${"0".repeat(64)}`;

/** Case-insensitive compare of two hex strings. */
const same = (a: string, b: string) => a.toLowerCase() === b.toLowerCase();

/**
 * Drill readiness (PRD.md §9, M13 groundwork): the checks that must hold before the team plays the hijack, each read
 * from the chain. It sends nothing. The hijack is a drill played by the team from the token owner's wallet; this screen
 * only says whether the loop is ready for it and, afterwards, whether a hijack is in effect.
 */
export function DrillReadiness() {
  const executor = CONTRACTS.alarmExecutor;
  const reactive = CONTRACTS.alarmReactive;
  const token = CONTRACTS.demoOftBase;
  const proxy = CALLBACK_PROXY[baseSepolia.id];

  const t = useTokenState(token, undefined);

  const lasnaReads = useReadContracts({
    allowFailure: true,
    query: { enabled: Boolean(reactive && token), refetchInterval: 15_000 },
    contracts: [
      { chainId: lasna.id, address: reactive ?? zeroAddress, abi: alarmReactiveAbi, functionName: "executor" },
      { chainId: lasna.id, address: REACTIVE_SYSTEM_CONTRACT, abi: payerAbi, functionName: "debt", args: [reactive ?? zeroAddress] },
      { chainId: lasna.id, address: reactive ?? zeroAddress, abi: alarmReactiveAbi, functionName: "pairs", args: [token ?? zeroAddress] },
      {
        chainId: lasna.id,
        address: reactive ?? zeroAddress,
        abi: alarmReactiveAbi,
        functionName: "peerBaseline",
        args: [BigInt(baseSepolia.id), token ?? zeroAddress, EID_X],
      },
      {
        chainId: lasna.id,
        address: reactive ?? zeroAddress,
        abi: alarmReactiveAbi,
        functionName: "delegateBaseline",
        args: [BigInt(baseSepolia.id), token ?? zeroAddress],
      },
      { chainId: lasna.id, address: REACTIVE_SYSTEM_CONTRACT, abi: payerAbi, functionName: "reserves", args: [reactive ?? zeroAddress] },
    ],
  });
  const baseReads = useReadContracts({
    allowFailure: true,
    query: { enabled: Boolean(executor), refetchInterval: 15_000 },
    contracts: [{ chainId: baseSepolia.id, address: proxy, abi: payerAbi, functionName: "debt", args: [executor ?? zeroAddress] }],
  });
  const reactiveBalance = useBalance({ chainId: lasna.id, address: reactive ?? undefined, query: { enabled: Boolean(reactive), refetchInterval: 15_000 } });
  const executorBalance = useBalance({ chainId: baseSepolia.id, address: executor ?? undefined, query: { enabled: Boolean(executor), refetchInterval: 15_000 } });

  const holders = useQuery({
    queryKey: ["drill-holders", executor, token],
    enabled: Boolean(executor && token),
    refetchInterval: 30_000,
    queryFn: async () => {
      const latest = await baseLogs.getBlockNumber();
      const logs = await getLogsChunked(baseLogs as unknown as PublicClient, {
        address: executor!,
        events: REGISTERED,
        fromBlock: ALARM_EXECUTOR_FROM_BLOCK,
        toBlock: latest,
        window: BASE_LOG_RANGE,
      });
      const users = logs.flatMap((l) => (l.eventName === "Registered" && l.args.baseToken && same(l.args.baseToken, token!) ? [l.args.user as Address] : []));
      return [...new Set(users.map((u) => u.toLowerCase() as Address))];
    },
  });

  // What each registered wallet could still be sold for: the executor takes at most min(balance, allowance).
  const holderList = holders.data ?? [];
  const holderReads = useReadContracts({
    allowFailure: true,
    query: { enabled: Boolean(executor && token) && holderList.length > 0, refetchInterval: 15_000 },
    contracts: holderList.flatMap((h) => [
      { chainId: baseSepolia.id, address: token ?? zeroAddress, abi: erc20Abi, functionName: "balanceOf" as const, args: [h] as const },
      { chainId: baseSepolia.id, address: token ?? zeroAddress, abi: erc20Abi, functionName: "allowance" as const, args: [h, executor ?? zeroAddress] as const },
    ]),
  });

  if (!executor || !reactive || !token) {
    return <Empty>AlarmExecutor, AlarmReactive or DemoOFT is missing from deployments/.</Empty>;
  }
  if (lasnaReads.isPending || baseReads.isPending || t.reads.isPending || reactiveBalance.isPending || executorBalance.isPending) {
    return <Reading what="Reading Lasna, Base Sepolia and the token…" />;
  }
  const failed = lasnaReads.error ?? baseReads.error ?? t.reads.error ?? reactiveBalance.error ?? executorBalance.error;
  if (failed) return <ReadError error={failed} />;

  const pick = <T,>(i: number): T | undefined => {
    const r = lasnaReads.data?.[i];
    return r?.status === "success" ? (r.result as T) : undefined;
  };
  const linkedExecutor = pick<Address>(0);
  const reactiveDebt = pick<bigint>(1);
  const pair = pick<readonly [Address, number, number, Address, boolean]>(2);
  const peerBase = pick<readonly [`0x${string}`, boolean]>(3);
  const delegateBase = pick<readonly [Address, boolean]>(4);
  const reactiveReserves = pick<bigint>(5);
  const proxyDebt = baseReads.data?.[0]?.status === "success" ? (baseReads.data[0].result as bigint) : undefined;

  const linked = linkedExecutor !== undefined && same(linkedExecutor, executor);
  const tracked = pair !== undefined && !same(pair[0], zeroAddress);
  const holderCount = holders.data?.length;
  // Wallets that still have tokens and an allowance for the executor: the ones a hijack would actually sell for.
  const sellable = holderList.filter((_, i) => {
    const bal = holderReads.data?.[2 * i];
    const allow = holderReads.data?.[2 * i + 1];
    return (
      bal?.status === "success" &&
      allow?.status === "success" &&
      (bal.result as bigint) > BigInt(0) &&
      (allow.result as bigint) > BigInt(0)
    );
  }).length;
  const holderReadsDone = holderList.length === 0 || (!holderReads.isPending && !holderReads.isError);

  const peerNow = t.peerX;
  const peerMatches = peerBase?.[1] && peerNow ? same(peerBase[0], peerNow) : undefined;
  const delegateMatches = delegateBase?.[1] && t.delegate ? same(delegateBase[0], t.delegate) : undefined;

  const checks: Check[] = [
    {
      id: "linked",
      title: "AlarmReactive sends its callbacks to AlarmExecutor",
      state: linked ? "ok" : "todo",
      detail: linked ? (
        <>executor() is {shortHex(executor)}</>
      ) : linkedExecutor === undefined ? (
        "executor() could not be read"
      ) : same(linkedExecutor, zeroAddress) ? (
        "executor() is still empty: setExecutor has not been sent"
      ) : (
        <>executor() is {shortHex(linkedExecutor)}, not {shortHex(executor)}</>
      ),
    },
    {
      id: "executor-eth",
      title: "AlarmExecutor holds ETH for callback fees",
      state: executorBalance.data && executorBalance.data.value > BigInt(0) ? "ok" : "todo",
      detail: `${formatEther(executorBalance.data?.value ?? BigInt(0))} ETH on Base Sepolia`,
    },
    {
      id: "executor-debt",
      title: "AlarmExecutor owes nothing to the callback proxy",
      state: proxyDebt === BigInt(0) ? "ok" : "todo",
      detail: proxyDebt === undefined ? "debt() could not be read" : `debt() is ${formatEther(proxyDebt)} ETH`,
    },
    {
      id: "reactive-funds",
      title: "AlarmReactive holds lREACT and owes nothing",
      state: reactiveDebt === BigInt(0) && (reactiveBalance.data?.value ?? BigInt(0)) + (reactiveReserves ?? BigInt(0)) > BigInt(0) ? "ok" : "todo",
      detail: `${formatEther(reactiveBalance.data?.value ?? BigInt(0))} lREACT in its balance, ${reactiveReserves === undefined ? "reserves unread" : `${formatEther(reactiveReserves)} in reserves`}, debt() ${reactiveDebt === undefined ? "unread" : formatEther(reactiveDebt)}`,
    },
    {
      id: "holder",
      title: "A holder is registered for the drill token",
      state: holderCount !== undefined && holderCount > 0 ? "ok" : "todo",
      detail: holders.isError
        ? "Registered events could not be read"
        : holderCount === undefined
          ? "Reading Registered events…"
          : holderCount === 0
            ? "No register yet"
            : `${holderCount} registered wallet${holderCount === 1 ? "" : "s"}`,
    },
    {
      id: "sellable",
      title: "A registered wallet still has tokens and allowance",
      state: holderReadsDone && sellable > 0 ? "ok" : "todo",
      detail: !holderReadsDone
        ? "Reading balances and allowances…"
        : holderList.length === 0
          ? "No registered wallet to read"
          : sellable === 0
            ? "None of the registered wallets has both, so a hijack would sell nothing. Approve again or send tokens"
            : `${sellable} of ${holderList.length} registered wallet${holderList.length === 1 ? "" : "s"}`,
    },
    {
      id: "tracked",
      title: "AlarmReactive tracks the token",
      state: tracked ? "ok" : "todo",
      detail: tracked ? <>Chain X twin {shortHex(pair![0])}</> : "Not tracked until the first register reaches AlarmReactive",
    },
    {
      id: "baseline",
      title: "Baselines are recorded on Base",
      state: peerBase?.[1] && delegateBase?.[1] ? "ok" : "todo",
      detail: `Peer for EID ${EID_X}: ${peerBase?.[1] ? "recorded" : "missing"}. Delegate: ${delegateBase?.[1] ? "recorded" : "missing"}`,
    },
    {
      id: "peer",
      title: "The token's peer still matches its baseline",
      state: peerMatches === undefined ? "todo" : peerMatches ? "ok" : "seen",
      detail:
        peerMatches === undefined ? (
          "No baseline to compare with yet"
        ) : peerMatches ? (
          <>Peer is {shortHex(`0x${peerBase![0].slice(-40)}`)}, as recorded</>
        ) : (
          <>
            Peer is now {shortHex(`0x${(peerNow ?? ZERO_WORD).slice(-40)}`)}, the baseline was{" "}
            {shortHex(`0x${peerBase![0].slice(-40)}`)}
          </>
        ),
    },
    {
      id: "delegate",
      title: "The token's delegate still matches its baseline",
      state: delegateMatches === undefined ? "todo" : delegateMatches ? "ok" : "seen",
      detail:
        delegateMatches === undefined ? (
          "No baseline to compare with yet"
        ) : delegateMatches ? (
          <>Delegate is {shortHex(delegateBase![0])}, as recorded</>
        ) : (
          <>
            Delegate is now {shortHex(t.delegate!)}, the baseline was {shortHex(delegateBase![0])}
          </>
        ),
    },
  ];

  const ready = checks.filter((c) => c.state === "ok").length;
  const seen = checks.some((c) => c.state === "seen");
  const verdict = seen ? "A hijack is in effect" : ready === checks.length ? "Ready for the hijack" : `${ready} of ${checks.length} ready`;

  return (
    <div className="flex flex-col gap-8">
      <Panel
        title="Before the hijack"
        id="readiness"
        aside={
          <span className="text-sm text-paper/60">
            Read on-chain, refreshed every 15 seconds. Token{" "}
            <SourceLink href={addressUrl(baseSepolia.id, token)} mono>
              {shortHex(token)}
            </SourceLink>
          </span>
        }
      >
        <p className="font-display text-[clamp(1.75rem,3.2vw,2.5rem)] leading-none tabular-nums">{verdict}</p>
        <ol className="mt-8 flex flex-col">
          {checks.map((c) => (
            <li key={c.id} className="grid grid-cols-[auto_minmax(0,1fr)] gap-x-3 gap-y-1 border-t border-paper/15 py-4 first:border-t-0 sm:grid-cols-[auto_minmax(0,1fr)_minmax(0,1.2fr)] sm:gap-x-6">
              <Lamp on={c.state !== "ok"} className="mt-2" />
              <span className={c.state === "ok" ? "text-paper" : "font-semibold"}>{c.title}</span>
              <span className="col-start-2 text-sm text-paper/70 sm:col-start-3 sm:pt-0.5">{c.detail}</span>
            </li>
          ))}
        </ol>
      </Panel>

      {seen ? (
        <Notice tone="alarm">
          A trust setting differs from its baseline. If this is a drill, the hijack was played by the team. Watch the
          alarm and the exit on Activity.
        </Notice>
      ) : null}

      <p className="max-w-2xl text-[15px] leading-relaxed text-paper/70">
        This screen only reads. The hijack is a real testnet transaction played by the team from the token owner&apos;s
        wallet, and so is every other drill step.{" "}
        <Link href="/dashboard/activity" className="underline underline-offset-4">
          Activity
        </Link>{" "}
        shows the alarm, the callback and the exit as they land, and{" "}
        <Link href="/dashboard/protection" className="underline underline-offset-4">
          My protection
        </Link>{" "}
        shows a wallet&apos;s position.
      </p>
    </div>
  );
}
