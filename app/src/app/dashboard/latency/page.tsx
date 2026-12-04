import type { Metadata } from "next";
import { G1LoopPanel } from "@/components/dashboard/G1LoopPanel";
import { LatencyPanel } from "@/components/dashboard/LatencyPanel";
import { PageHeader, Panel } from "@/components/dashboard/ui";

export const metadata: Metadata = { title: "Latency · nothief" };

export default function LatencyPage() {
  return (
    <div className="flex flex-col gap-12">
      <PageHeader title="From hijack to exit, in seconds">
        <p>
          From the hijack event to the callback that starts the exit. Measured with block timestamps from our own runs,
          never block counts.
        </p>
      </PageHeader>
      <LatencyPanel />
      <Panel title="Gate G1: the keeperless loop" id="g1">
        <G1LoopPanel />
      </Panel>
    </div>
  );
}
