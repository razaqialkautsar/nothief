import type { Metadata } from "next";
import { DrillReadiness } from "@/components/dashboard/DrillReadiness";
import { PageHeader } from "@/components/dashboard/ui";

export const metadata: Metadata = { title: "Drill · nothief" };

export default function DrillPage() {
  return (
    <div className="flex flex-col gap-12">
      <PageHeader title="Drill">
        <p>
          A drill is a real transaction on testnet, played by the team: a hijack of the drill token, then the alarm and
          the exit. This screen shows whether the loop is ready for it, read from the chain.
        </p>
      </PageHeader>
      <DrillReadiness />
    </div>
  );
}
