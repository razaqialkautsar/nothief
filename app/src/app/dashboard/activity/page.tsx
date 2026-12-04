import type { Metadata } from "next";
import { ActivityFeed } from "@/components/dashboard/ActivityFeed";
import { Notice, PageHeader } from "@/components/dashboard/ui";

export const metadata: Metadata = { title: "Activity · nothief" };

export default function ActivityPage() {
  return (
    <div className="flex flex-col gap-12">
      <PageHeader title="Activity">
        <p>
          Alarms, callbacks and exits, each linked to its transaction. Read from AlarmReactive on Lasna and
          AlarmExecutor on Base Sepolia.
        </p>
      </PageHeader>
      <Notice>
        This is the AlarmReactive deployed for the end-to-end run, read from its deploy block. The earlier drills (2 Dec
        2026) ran on a previous deployment; their tx hashes are in docs/gates.md. Swaps and USDC payouts appear here once
        a drill reaches AlarmExecutor.
      </Notice>
      <ActivityFeed />
    </div>
  );
}
