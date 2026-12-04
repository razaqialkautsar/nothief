import type { Metadata } from "next";
import { ProtectionPanel } from "@/components/dashboard/ProtectionPanel";
import { PageHeader } from "@/components/dashboard/ui";

export const metadata: Metadata = { title: "My protection · nothief" };

export default function ProtectionPage() {
  return (
    <div className="flex flex-col gap-12">
      <PageHeader title="My protection">
        <p>
          What the executor can sell for you, and whether the token&apos;s bridge trust still matches the baseline
          AlarmReactive watches. Read live for the connected wallet.
        </p>
      </PageHeader>
      <ProtectionPanel />
    </div>
  );
}
