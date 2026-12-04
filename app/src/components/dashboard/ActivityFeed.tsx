"use client";

import { useQuery } from "@tanstack/react-query";
import {
  type Address,
  type Hash,
  type PublicClient,
  createPublicClient,
  erc20Abi,
  formatEther,
  formatUnits,
  http,
  numberToHex,
  toFunctionSelector,
} from "viem";
import { usePublicClient } from "wagmi";
import { alarmExecutorAbi, alarmReactiveAbi } from "@/config/abis";
import { BASE_SEPOLIA_LOG_RPC, baseSepolia, chainById, lasna } from "@/config/chains";
import {
  ALARM_EXECUTOR_FROM_BLOCK,
  ALARM_REACTIVE_FROM_BLOCK,
  BASE_LOG_RANGE,
  CONTRACTS,
  LASNA_LOG_RANGE,
  USDC_DECIMALS,
} from "@/config/protocol";
import { addressUrl, shortHex, txUrl, utc } from "@/lib/explorer";
import { getLogsChunked } from "@/lib/logs";
import { shortDecimal } from "@/lib/price";
import { SourceLink } from "./SourceLink";
import { Empty, ReadError, Reading } from "./ui";

const SELECTOR = {
  [toFunctionSelector("onAlarm(address,address,uint8,uint256,uint256,uint256)")]: "onAlarm",
  [toFunctionSelector("onConfirm(address,address,uint256)")]: "onConfirm",
} as Record<string, string>;

/** `AlarmReactive.REASON_*`: which trust setting changed, and on which side. */
const REASON: Record<number, string> = {
  1: "Peer changed on Base",
  2: "Peer changed on chain X",
  3: "Delegate changed on Base",
  4: "Delegate changed on chain X",
};

/** `AlarmExecutor.PHASE_*` and `STEP_*`. */
const PHASE: Record<number, string> = { 1: "alarm", 2: "confirmation" };
const STEP: Record<number, string> = { 1: "full amount", 2: "half", 3: "the rest" };

const REACTIVE_EVENTS = alarmReactiveAbi.filter((item) => item.type === "event");
const EXECUTOR_EVENTS = alarmExecutorAbi.filter((item) => item.type === "event");

/**
 * Event reads on Base Sepolia go through an RPC that accepts wide `getLogs` windows (`config/chains.ts`). Wallet reads
 * and transactions keep using the app's own transport.
 */
const baseLogs = createPublicClient({ chain: baseSepolia, transport: http(BASE_SEPOLIA_LOG_RPC) });

type Entry = { kind: "alarm" | "exit" | "info" | "callback"; text: string; origin?: { chainId: number; hash: Hash } };
type Row = { chainId: number; hash: Hash; block: bigint; timestamp: bigint; entries: Entry[] };

/**
 * Activity (PRD.md §9): `AlarmReactive` events on Lasna and `AlarmExecutor` events on Base Sepolia, one row per tx,
 * newest first. Each callback request carries the origin tx hash (`CallbackRequested.originTxHash`), so the row links
 * back to the cause.
 */
export function ActivityFeed() {
  const lasnaClient = usePublicClient({ chainId: lasna.id });
  const reactive = CONTRACTS.alarmReactive;
  const executor = CONTRACTS.alarmExecutor;

  const query = useQuery({
    queryKey: ["activity", reactive, executor],
    enabled: Boolean(lasnaClient && (reactive || executor)),
    refetchInterval: 30_000,
    queryFn: async (): Promise<Row[]> => {
      const [lasnaRows, baseRows] = await Promise.all([
        reactive ? reactiveRows(lasnaClient! as unknown as PublicClient, reactive) : [],
        executor ? executorRows(baseLogs as unknown as PublicClient, executor) : [],
      ]);
      return [...lasnaRows, ...baseRows]
        .filter((r) => r.entries.length > 0)
        .sort((a, b) => Number(b.timestamp - a.timestamp));
    },
  });

  if (!reactive && !executor) return <Empty>Neither AlarmReactive nor AlarmExecutor is deployed.</Empty>;
  if (query.isPending) return <Reading what="Reading AlarmReactive on Lasna and AlarmExecutor on Base Sepolia…" />;
  if (query.isError) return <ReadError error={query.error} />;

  return (
    <ol className="flex flex-col">
      {query.data.length === 0 ? (
        <li>
          <Empty>No alarm, callback or exit yet.</Empty>
        </li>
      ) : null}
      {query.data.map((row) => (
        <li
          key={`${row.chainId}-${row.hash}`}
          className="grid gap-x-8 gap-y-3 border-t border-paper/15 py-5 md:grid-cols-[13rem_minmax(0,1fr)]"
        >
          <div className="flex flex-wrap gap-x-3 gap-y-1 text-sm md:flex-col">
            <span className="font-mono text-paper/80">{utc(row.timestamp)}</span>
            <span className="text-paper/60">
              {chainById(row.chainId)?.name ?? `Chain ${row.chainId}`} tx{" "}
              <SourceLink href={txUrl(row.chainId, row.hash)} mono>
                {shortHex(row.hash)}
              </SourceLink>
            </span>
          </div>
          <ul className="flex min-w-0 flex-col gap-2">
            {row.entries.map((entry, i) => (
              <li key={i} className="flex items-baseline gap-3 text-[15px]">
                <span
                  aria-hidden="true"
                  className={`size-2 shrink-0 translate-y-[-1px] rounded-full ${
                    entry.kind === "alarm"
                      ? "bg-alarm"
                      : entry.kind === "exit" || entry.kind === "callback"
                        ? "bg-paper"
                        : "border border-paper/50"
                  }`}
                />
                <span className="flex min-w-0 flex-wrap items-baseline gap-x-3 gap-y-1">
                  <span className={`break-words ${entry.kind === "alarm" || entry.kind === "exit" ? "font-semibold" : ""}`}>
                    {entry.text}
                  </span>
                  {entry.origin ? (
                    <span className="text-sm text-paper/60">
                      caused by {chainById(entry.origin.chainId)?.name ?? `chain ${entry.origin.chainId}`} tx{" "}
                      <SourceLink href={txUrl(entry.origin.chainId, entry.origin.hash)} mono>
                        {shortHex(entry.origin.hash)}
                      </SourceLink>
                    </span>
                  ) : null}
                </span>
              </li>
            ))}
          </ul>
        </li>
      ))}
      <li className="border-t border-paper/15 pt-5 text-sm leading-relaxed text-paper/60">
        Source: every event of{" "}
        {reactive ? (
          <>
            <SourceLink href={addressUrl(lasna.id, reactive)} mono>
              AlarmReactive {shortHex(reactive)}
            </SourceLink>{" "}
            on Lasna since block {ALARM_REACTIVE_FROM_BLOCK.toString()}
          </>
        ) : null}
        {reactive && executor ? " and of " : null}
        {executor ? (
          <>
            <SourceLink href={addressUrl(baseSepolia.id, executor)} mono>
              AlarmExecutor {shortHex(executor)}
            </SourceLink>{" "}
            on Base Sepolia since block {ALARM_EXECUTOR_FROM_BLOCK.toString()}
          </>
        ) : null}
        .
      </li>
    </ol>
  );
}

async function blockTimes(client: PublicClient, blocks: bigint[]): Promise<Map<bigint, bigint>> {
  const unique = [...new Set(blocks)];
  const times = await Promise.all(unique.map((blockNumber) => client.getBlock({ blockNumber })));
  return new Map(times.map((b) => [b.number!, b.timestamp]));
}

function groupByTx<T extends { transactionHash: Hash | null; blockNumber: bigint | null }>(logs: T[]) {
  const byTx = new Map<Hash, T[]>();
  for (const log of logs) {
    if (!log.transactionHash) continue;
    byTx.set(log.transactionHash, [...(byTx.get(log.transactionHash) ?? []), log]);
  }
  return byTx;
}

async function reactiveRows(client: PublicClient, reactive: Address): Promise<Row[]> {
  const latest = await client.getBlockNumber();
  const logs = await getLogsChunked(client, {
    address: reactive,
    events: REACTIVE_EVENTS,
    fromBlock: ALARM_REACTIVE_FROM_BLOCK,
    toBlock: latest,
    window: LASNA_LOG_RANGE,
  });
  const byTx = groupByTx(logs);
  const times = await blockTimes(
    client,
    [...byTx.values()].map((l) => l[0].blockNumber!),
  );

  return [...byTx.entries()].map(([hash, txLogs]) => {
    const block = txLogs[0].blockNumber!;
    // The chain the cause happened on: from the alarm or confirmation in the same tx, else Base (Progress and
    // ExitCompleted are executor events on Base).
    const causeChain = txLogs.reduce<number>((acc, log) => {
      if (log.eventName === "Alarm" || log.eventName === "S2Confirmed") return Number(log.args.chainId);
      return acc;
    }, baseSepolia.id);
    const entries = txLogs.flatMap((log): Entry[] => {
      switch (log.eventName) {
        case "Alarm":
          return [
            {
              kind: "alarm",
              text: `${REASON[log.args.reason!] ?? `Reason ${log.args.reason}`}${log.args.exitStarted ? ", exit started" : ", baseline updated (exit already running)"}`,
            },
          ];
        case "S2Armed":
          return [{ kind: "info", text: `S2 armed: watching for tokens from EID ${log.args.srcEid}` }];
        case "S2Confirmed":
          return [
            {
              kind: "alarm",
              text: `S2 confirmed: tokens arrived from EID ${log.args.srcEid}${log.args.exitStarted ? ", remainder exit started" : ""}`,
            },
          ];
        case "ExitRunEnded":
          return [{ kind: "info", text: `Exit run ended (${PHASE[log.args.phase!] ?? log.args.phase} phase)` }];
        case "RunReset":
          return [{ kind: "info", text: "Stuck run cleared by the owner (resetRun)" }];
        case "TokenTracked":
          return [{ kind: "info", text: `Token tracked: ${shortHex(log.args.baseToken!)} with its pool and chain X twin` }];
        case "CallbackRequested":
          return [
            {
              kind: "callback",
              text: `Callback ${SELECTOR[log.args.selector!] ?? log.args.selector} requested, cursor ${log.args.cursor}`,
              origin: { chainId: causeChain, hash: numberToHex(log.args.originTxHash!, { size: 32 }) },
            },
          ];
        default:
          return [];
      }
    });
    return { chainId: lasna.id, hash, block, timestamp: times.get(block) ?? BigInt(0), entries };
  });
}

async function executorRows(client: PublicClient, executor: Address): Promise<Row[]> {
  const latest = await client.getBlockNumber();
  const logs = await getLogsChunked(client, {
    address: executor,
    events: EXECUTOR_EVENTS,
    fromBlock: ALARM_EXECUTOR_FROM_BLOCK,
    toBlock: latest,
    window: BASE_LOG_RANGE,
  });
  const byTx = groupByTx(logs);

  // Symbols and decimals of the tokens sold, read once per token, for readable exit amounts.
  const tokens = [
    ...new Set(
      logs.flatMap((l) => ("baseToken" in l.args && l.args.baseToken ? [l.args.baseToken as Address] : [])),
    ),
  ];
  const meta = new Map<string, { symbol: string; decimals: number }>();
  await Promise.all(
    tokens.map(async (token) => {
      const [symbol, decimals] = await Promise.all([
        client.readContract({ address: token, abi: erc20Abi, functionName: "symbol" }).catch(() => shortHex(token)),
        client.readContract({ address: token, abi: erc20Abi, functionName: "decimals" }).catch(() => 18),
      ]);
      meta.set(token.toLowerCase(), { symbol, decimals });
    }),
  );
  const amount = (token: Address | undefined, value: bigint | undefined) => {
    const m = token ? meta.get(token.toLowerCase()) : undefined;
    return `${shortDecimal(formatUnits(value ?? BigInt(0), m?.decimals ?? 18))} ${m?.symbol ?? "tokens"}`;
  };
  const symbol = (token: Address | undefined) => (token ? meta.get(token.toLowerCase())?.symbol : undefined) ?? "a token";
  const usdc = (value: bigint | undefined) => `${shortDecimal(formatUnits(value ?? BigInt(0), USDC_DECIMALS))} USDC`;
  const who = (user: Address | undefined) => (user ? shortHex(user) : "a holder");

  const times = await blockTimes(
    client,
    [...byTx.values()].map((l) => l[0].blockNumber!),
  );

  return [...byTx.entries()].map(([hash, txLogs]) => {
    const block = txLogs[0].blockNumber!;
    const entries = txLogs.flatMap((log): Entry[] => {
      switch (log.eventName) {
        case "Registered":
          return [{ kind: "info", text: `${who(log.args.user)} registered ${symbol(log.args.baseToken)}` }];
        case "DepositReceived":
          return [{ kind: "info", text: `${who(log.args.user)} deposited ${shortDecimal(formatEther(log.args.amount ?? BigInt(0)))} ETH for callback fees` }];
        case "SettingsUpdated":
          return [{ kind: "info", text: `${who(log.args.user)} updated their settings` }];
        case "Unregistered":
          return [{ kind: "info", text: `${who(log.args.user)} stopped protection` }];
        case "AlarmReceived":
          return [{ kind: "callback", text: `onAlarm received (${REASON[log.args.reason!] ?? `reason ${log.args.reason}`}), cursor ${log.args.cursor}` }];
        case "ConfirmReceived":
          return [{ kind: "callback", text: `onConfirm received, cursor ${log.args.cursor}` }];
        case "ExitExecuted":
          return [
            {
              kind: "exit",
              text: `Sold ${amount(log.args.baseToken, log.args.amountIn)} for ${usdc(log.args.amountOut)}, paid to ${who(log.args.user)} (${PHASE[log.args.phase!] ?? log.args.phase} phase, ${STEP[log.args.step!] ?? `step ${log.args.step}`})`,
            },
          ];
        case "ExitFailed":
          return [
            {
              kind: "alarm",
              text: `Sell failed for ${who(log.args.user)}: ${amount(log.args.baseToken, log.args.amountIn)}, minimum ${usdc(log.args.minOut)} (${STEP[log.args.step!] ?? `step ${log.args.step}`})`,
            },
          ];
        case "ExitSkipped":
          return [{ kind: "info", text: `Nothing to sell for ${who(log.args.user)}: no balance or allowance` }];
        case "ExitDeferred":
          return [{ kind: "info", text: `${who(log.args.user)} moved to the next batch, sold first there` }];
        case "ExitOutOfGas":
          return [{ kind: "alarm", text: `Batch out of gas before the next step for ${who(log.args.user)}` }];
        case "Progress":
          return [{ kind: "info", text: `Batch done, next batch starts at holder ${log.args.nextCursor}` }];
        case "ExitCompleted":
          return [{ kind: "info", text: `Every holder processed (${PHASE[log.args.phase!] ?? log.args.phase} phase)` }];
        default:
          return [];
      }
    });
    return { chainId: baseSepolia.id, hash, block, timestamp: times.get(block) ?? BigInt(0), entries };
  });
}
