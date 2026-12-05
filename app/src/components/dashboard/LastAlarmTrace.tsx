"use client";

import { useQuery } from "@tanstack/react-query";
import { usePublicClient } from "wagmi";
import { baseSepolia, chainById, lasna } from "@/config/chains";
import { ALARM_RUNS, ALARM_RUNS_DOC_URL, TX_HASHES_DOC_URL, type EvidenceStep } from "@/config/gateEvidence";
import { shortHex, txUrl, utc } from "@/lib/explorer";
import { SourceLink } from "./SourceLink";
import { Lamp, ReadError, Reading } from "./ui";

/** The latest S1 alarm with the real executor: a hijack on Base, traced to the callback that sells. */
const RUN = [...ALARM_RUNS].reverse().find((r) => r.executor === "AlarmExecutor" && r.trigger !== "S2 fake mint")!;

const STOPS = [
  { key: "origin", title: "Hijack", note: RUN.trigger === "S1 delegate change" ? "setDelegate to a new address" : "setPeer to the attacker" },
  { key: "reactive", title: "Alarm", note: "AlarmReactive sees the change" },
  { key: "callback", title: "Exit", note: "onAlarm sells the holders' tokens to USDC" },
] as const;

/**
 * Overview moment: one real alarm, read from its three receipts. The seconds are measured between the two Base
 * Sepolia blocks only; the Lasna time is shown for order, because the two clocks are not aligned to the second.
 */
export function LastAlarmTrace() {
  const base = usePublicClient({ chainId: baseSepolia.id });
  const lasnaClient = usePublicClient({ chainId: lasna.id });

  const query = useQuery({
    queryKey: ["last-alarm-trace", RUN.callback.hash],
    enabled: Boolean(base && lasnaClient),
    staleTime: Infinity,
    queryFn: async () => {
      const time = async (step: EvidenceStep) => {
        const client = step.chainId === lasna.id ? lasnaClient! : base!;
        const receipt = await client.getTransactionReceipt({ hash: step.hash });
        const block = await client.getBlock({ blockNumber: receipt.blockNumber });
        return block.timestamp;
      };
      const [origin, reactive, callback] = await Promise.all([time(RUN.origin), time(RUN.reactive), time(RUN.callback)]);
      return { origin, reactive, callback };
    },
  });

  return (
    <section aria-labelledby="trace" className="rounded-2xl border border-paper/15 p-5 md:p-7">
      <header className="flex flex-wrap items-baseline justify-between gap-x-6 gap-y-2">
        <h2 id="trace" className="font-display text-2xl">
          Last drill alarm
        </h2>
        <p className="text-sm text-paper/60">
          {RUN.label}, played by the team on testnet ·{" "}
          <SourceLink href={RUN.label === "Run 3" ? ALARM_RUNS_DOC_URL : TX_HASHES_DOC_URL}>
            {RUN.label === "Run 3" ? "docs/gates.md" : "docs/tx-hashes.md"}
          </SourceLink>
        </p>
      </header>

      {query.isPending ? (
        <div className="mt-6">
          <Reading what="Reading the three receipts…" />
        </div>
      ) : query.isError ? (
        <div className="mt-6">
          <ReadError error={query.error} />
        </div>
      ) : (
        <div className="mt-8 grid gap-8 lg:grid-cols-[auto_minmax(0,1fr)] lg:items-center lg:gap-12">
          <p className="flex items-baseline gap-3">
            <span className="font-display text-[clamp(3.5rem,7vw,5.5rem)] leading-none tabular-nums">
              {Number(query.data.callback - query.data.origin)} s
            </span>
            <span className="max-w-[12rem] text-sm leading-snug text-paper/70">from the hijack block to the exit callback, both on Base Sepolia</span>
          </p>

          <ol className="grid gap-4 md:grid-cols-3">
            {STOPS.map((stop, i) => {
              const step = RUN[stop.key];
              return (
                <li key={stop.key} className="relative flex flex-col gap-1.5 border-t border-paper/25 pt-4">
                  <span className="flex items-center gap-2 font-semibold">
                    <Lamp on={i === 0} />
                    {stop.title}
                  </span>
                  <span className="text-sm text-paper/70">{stop.note}</span>
                  <span className="mt-1 font-mono text-xs text-paper/70">
                    {utc(query.data[stop.key])} · {chainById(step.chainId)?.name}
                  </span>
                  <SourceLink href={txUrl(step.chainId, step.hash)} mono>
                    {shortHex(step.hash)}
                  </SourceLink>
                </li>
              );
            })}
          </ol>
        </div>
      )}
    </section>
  );
}
