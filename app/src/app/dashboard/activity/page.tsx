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
        This AlarmReactive deployment is the one from the drills played by the team (from 2 Dec 2026). Its executor is AlarmProbe, a
        stand-in that receives each callback and swaps nothing. Swaps and USDC payouts appear once AlarmExecutor is
        deployed.
      </Notice>
      <ActivityFeed />
    </div>
  );
}
