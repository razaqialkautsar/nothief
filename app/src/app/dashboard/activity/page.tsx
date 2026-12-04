import type { Metadata } from "next";
import { ActivityFeed } from "@/components/dashboard/ActivityFeed";
import { Notice, PageHeader } from "@/components/dashboard/ui";

export const metadata: Metadata = { title: "Activity · nothief" };

export default function ActivityPage() {
  return (
    <div className="flex flex-col gap-12">
      <PageHeader title="Activity">
        <p>
          Alarms, confirmations and callbacks, each linked to the transaction that caused it. Read from AlarmReactive on
          Lasna.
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
