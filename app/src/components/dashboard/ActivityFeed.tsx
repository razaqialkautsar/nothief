"use client";

import { useQuery } from "@tanstack/react-query";
import { type Hash, type PublicClient, numberToHex, toFunctionSelector } from "viem";
import { usePublicClient } from "wagmi";
import { alarmReactiveAbi } from "@/config/abis";
import { baseSepolia, chainById, lasna } from "@/config/chains";
import { ALARM_REACTIVE_FROM_BLOCK, CONTRACTS, LASNA_LOG_RANGE } from "@/config/protocol";
import { addressUrl, shortHex, txUrl, utc } from "@/lib/explorer";
import { getLogsChunked } from "@/lib/logs";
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

const EVENTS = alarmReactiveAbi.filter((item) => item.type === "event");

type Entry = { kind: "alarm" | "info" | "callback"; text: string; origin?: { chainId: number; hash: Hash } };
type Row = { hash: Hash; block: bigint; timestamp: bigint; entries: Entry[] };

/**
 * Activity (PRD.md §9) from `AlarmReactive` events on Lasna: one row per reactive tx, newest first. Each callback
 * request carries the origin tx hash (`CallbackRequested.originTxHash`), so the row links back to the cause.
 */
export function ActivityFeed() {
  const client = usePublicClient({ chainId: lasna.id });
  const reactive = CONTRACTS.alarmReactive;

  const query = useQuery({
    queryKey: ["activity", reactive],
    enabled: Boolean(client && reactive),
    refetchInterval: 30_000,
    queryFn: async (): Promise<Row[]> => {
      const latest = await client!.getBlockNumber();
      const logs = await getLogsChunked(client! as unknown as PublicClient, {
        address: reactive!,
        events: EVENTS,
        fromBlock: ALARM_REACTIVE_FROM_BLOCK,
        toBlock: latest,
        window: LASNA_LOG_RANGE,
      });

      const byTx = new Map<Hash, typeof logs>();
      for (const log of logs) {
        if (!log.transactionHash) continue;
        byTx.set(log.transactionHash, [...(byTx.get(log.transactionHash) ?? []), log]);
      }

      const rows = await Promise.all(
        [...byTx.entries()].map(async ([hash, txLogs]) => {
          const block = txLogs[0].blockNumber!;
          const { timestamp } = await client!.getBlock({ blockNumber: block });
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
                return [{ kind: "alarm", text: `S2 confirmed: tokens arrived from EID ${log.args.srcEid}${log.args.exitStarted ? ", remainder exit started" : ""}` }];
              case "ExitRunEnded":
                return [{ kind: "info", text: `Exit run ended (${log.args.phase === 1 ? "alarm" : "confirmation"} phase)` }];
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
          return { hash, block, timestamp, entries };
        }),
      );
      return rows.filter((r) => r.entries.length > 0).sort((a, b) => Number(b.block - a.block));
    },
  });

  if (!reactive) return <Empty>AlarmReactive is not deployed.</Empty>;
  if (query.isPending) return <Reading what="Reading AlarmReactive events on Lasna…" />;
  if (query.isError) return <ReadError error={query.error} />;
  if (query.data.length === 0) return <Empty>AlarmReactive has not raised an alarm or requested a callback.</Empty>;

  return (
    <ol className="flex flex-col">
      {query.data.map((row) => (
        <li key={row.hash} className="grid gap-x-8 gap-y-3 border-t border-paper/15 py-5 md:grid-cols-[13rem_1fr]">
          <div className="flex flex-col gap-1 text-sm">
            <span className="font-mono text-paper/80">{utc(row.timestamp)}</span>
            <span className="text-paper/60">
              Lasna tx{" "}
              <SourceLink href={txUrl(lasna.id, row.hash)} mono>
                {shortHex(row.hash)}
              </SourceLink>
            </span>
          </div>
          <ul className="flex flex-col gap-2">
            {row.entries.map((entry, i) => (
              <li key={i} className="flex flex-wrap items-baseline gap-x-3 gap-y-1 text-[15px]">
                <span
                  aria-hidden="true"
                  className={`size-2 shrink-0 translate-y-[-1px] rounded-full ${entry.kind === "alarm" ? "bg-alarm" : entry.kind === "callback" ? "bg-paper" : "border border-paper/50"}`}
                />
                <span className={entry.kind === "alarm" ? "font-semibold" : undefined}>{entry.text}</span>
                {entry.origin ? (
                  <span className="text-sm text-paper/60">
                    caused by {chainById(entry.origin.chainId)?.name ?? `chain ${entry.origin.chainId}`} tx{" "}
                    <SourceLink href={txUrl(entry.origin.chainId, entry.origin.hash)} mono>
                      {shortHex(entry.origin.hash)}
                    </SourceLink>
                  </span>
                ) : null}
              </li>
            ))}
          </ul>
        </li>
      ))}
      <li className="border-t border-paper/15 pt-5 text-sm leading-relaxed text-paper/60">
        Source: every event of{" "}
        <SourceLink href={addressUrl(lasna.id, reactive)} mono>
          AlarmReactive {shortHex(reactive)}
        </SourceLink>{" "}
        since its deploy block {ALARM_REACTIVE_FROM_BLOCK.toString()}.
      </li>
    </ol>
  );
}
