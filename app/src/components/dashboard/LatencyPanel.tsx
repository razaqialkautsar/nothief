"use client";

import { useQuery } from "@tanstack/react-query";
import { usePublicClient } from "wagmi";
import { baseSepolia, lasna } from "@/config/chains";
import { ALARM_RUNS, ALARM_RUNS_DOC_URL, TX_HASHES_DOC_URL, type EvidenceStep } from "@/config/gateEvidence";
import { blockUrl, shortHex, txUrl, utc } from "@/lib/explorer";
import { SourceLink } from "./SourceLink";
import { ReadError, Reading } from "./ui";

type Timed = EvidenceStep & { block: bigint; timestamp: bigint; success: boolean };
type RunRead = { label: string; trigger: string; executor: string; origin: Timed; reactive: Timed; callback: Timed; seconds: number };

/** Nearest-rank percentile, the same method as `scripts/latency.sh`. */
function rank(sorted: number[], p: number): number {
  const r = Math.max(1, Math.ceil((p * sorted.length) / 100));
  return sorted[r - 1];
}

/**
 * Latency (PRD.md §9, M14): origin event → callback, from block timestamps read on-chain. Origin and callback are both
 * on Base Sepolia in every run so far, so no cross-chain clock difference is in the number.
 */
export function LatencyPanel() {
  const base = usePublicClient({ chainId: baseSepolia.id });
  const lasnaClient = usePublicClient({ chainId: lasna.id });

  const query = useQuery({
    queryKey: ["latency-alarm-runs"],
    enabled: Boolean(base && lasnaClient),
    staleTime: Infinity,
    queryFn: async (): Promise<RunRead[]> => {
      const time = async (step: EvidenceStep): Promise<Timed> => {
        const client = step.chainId === lasna.id ? lasnaClient! : base!;
        const receipt = await client.getTransactionReceipt({ hash: step.hash });
        const block = await client.getBlock({ blockNumber: receipt.blockNumber });
        return { ...step, block: receipt.blockNumber, timestamp: block.timestamp, success: receipt.status === "success" };
      };
      return Promise.all(
        ALARM_RUNS.map(async (run) => {
          const [origin, reactive, callback] = await Promise.all([time(run.origin), time(run.reactive), time(run.callback)]);
          return { label: run.label, trigger: run.trigger, executor: run.executor, origin, reactive, callback, seconds: Number(callback.timestamp - origin.timestamp) };
        }),
      );
    },
  });

  if (query.isPending) return <Reading what="Reading receipts and block times…" />;
  if (query.isError) return <ReadError error={query.error} />;

  // The headline is for the real executor only: AlarmProbe swaps nothing, so its runs show the alarm path, not the exit.
  const valid = query.data.filter((r) => r.executor === "AlarmExecutor" && r.origin.success && r.callback.success);
  const sorted = valid.map((r) => r.seconds).sort((a, b) => a - b);
  const n = sorted.length;

  return (
    <div className="flex flex-col gap-10">
      <dl className="grid grid-cols-3 gap-px overflow-hidden rounded-2xl border border-paper/15 bg-paper/15">
        {[
          ["p50", n ? `${rank(sorted, 50)} s` : "—"],
          ["p95", n ? `${rank(sorted, 95)} s` : "—"],
          ["n", String(n)],
        ].map(([label, value]) => (
          <div key={label} className="flex flex-col gap-2 bg-ink p-5 md:p-7">
            <dt className="text-sm text-paper/70">{label}</dt>
            <dd className="font-display text-[clamp(2rem,4vw,3.25rem)] leading-none">{value}</dd>
          </div>
        ))}
      </dl>
      <p className="-mt-6 max-w-3xl text-sm leading-relaxed text-paper/70">
        Origin event to callback, both on Base Sepolia, from block timestamps (whole seconds, so each value is ±1 s).
        Nearest-rank percentiles, the method of <code>scripts/latency.sh</code>. With n = {n}, p95 is the slowest run, not a
        tail estimate. The figures count only the runs whose callback went to the real AlarmExecutor; the 2 Dec runs went
        to AlarmProbe, which swaps nothing, and are listed for comparison.
      </p>

      <div className="overflow-x-auto">
        <table className="w-full min-w-[860px] border-collapse text-left text-[15px]">
          <thead className="text-sm text-paper/60">
            <tr className="border-b border-paper/15">
              <th className="py-3 pr-4 font-medium">Run</th>
              <th className="py-3 pr-4 font-medium">Origin event · Base</th>
              <th className="py-3 pr-4 font-medium">Reactive tx · Lasna</th>
              <th className="py-3 pr-4 font-medium">Callback · Base</th>
              <th className="py-3 font-medium">Origin → callback</th>
            </tr>
          </thead>
          <tbody>
            {query.data.map((run) => (
              <tr key={run.callback.hash} className="border-b border-paper/10 align-top">
                <td className="py-4 pr-4">
                  <span className="font-semibold">{run.label}</span>
                  <span className="block text-sm text-paper/70">{run.trigger}</span>
                  <span className="block text-sm text-paper/70">{run.executor}</span>
                </td>
                {[run.origin, run.reactive, run.callback].map((step) => (
                  <td key={step.hash} className="py-4 pr-4">
                    <span className="block text-sm text-paper/70">{step.label}</span>
                    <SourceLink href={txUrl(step.chainId, step.hash)} mono>
                      {shortHex(step.hash)}
                    </SourceLink>
                    {step.success ? null : <span className="ml-2 text-alarm">reverted</span>}
                    <span className="mt-1 block font-mono text-xs text-paper/70">
                      <SourceLink href={blockUrl(step.chainId, step.block)}>{utc(step.timestamp)}</SourceLink>
                    </span>
                  </td>
                ))}
                <td className="py-4 font-display text-2xl">{run.seconds} s</td>
              </tr>
            ))}
          </tbody>
        </table>
      </div>

      <ul className="flex list-disc flex-col gap-1.5 pl-5 text-sm leading-relaxed text-paper/70">
        <li>
          Drills played by the team on 2 and 5 Dec 2026. Source: <SourceLink href={ALARM_RUNS_DOC_URL}>docs/gates.md</SourceLink>{" "}
          and <SourceLink href={TX_HASHES_DOC_URL}>docs/tx-hashes.md</SourceLink>.
        </li>
        <li>
          The Lasna time is shown for order only. Lasna and Base clocks are not aligned to the second, so it is not used in
          the number.
        </li>
        <li>
          Each real-executor run is one measurement (n = 1 per trigger). Run 4 sold two wallets in one callback; the other
          runs sold one.
        </li>
      </ul>
    </div>
  );
}
