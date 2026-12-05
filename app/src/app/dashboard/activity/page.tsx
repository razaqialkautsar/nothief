import type { Metadata } from "next";
import { ActivityFeed } from "@/components/dashboard/ActivityFeed";
import { PageHeader } from "@/components/dashboard/ui";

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
      <ActivityFeed />
    </div>
  );
}
