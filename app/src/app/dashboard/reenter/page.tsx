import type { Metadata } from "next";
import { ReenterPanel } from "@/components/dashboard/ReenterPanel";
import { PageHeader } from "@/components/dashboard/ui";

export const metadata: Metadata = { title: "Re-enter · nothief" };

export default function ReenterPage() {
  return (
    <div className="flex flex-col gap-12">
      <PageHeader title="Buy back after a false alarm">
        <p>Swap USDC back into the token from your own wallet, at the pool price, in one transaction.</p>
      </PageHeader>
      <ReenterPanel />
    </div>
  );
}
