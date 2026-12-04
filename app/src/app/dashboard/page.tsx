import { ChainCards } from "@/components/dashboard/ChainCards";
import { HealthPanel } from "@/components/dashboard/HealthPanel";
import { LastAlarmTrace } from "@/components/dashboard/LastAlarmTrace";
import { Notice, PageHeader } from "@/components/dashboard/ui";
import { CONTRACTS } from "@/config/protocol";

export default function OverviewPage() {
  return (
    <div className="flex flex-col gap-16">
      <div className="flex flex-col gap-8">
        <PageHeader title="The loop on testnet">
          <p>
            Base Sepolia, Ethereum Sepolia and Reactive Lasna. Every number on these screens is read on-chain and links
            to its source. Drills are real transactions, played by the team.
          </p>
        </PageHeader>
        {CONTRACTS.alarmExecutor ? null : (
          <Notice>
            <span className="font-semibold">AlarmExecutor is not deployed yet.</span> Registration and exits open when
            its address is in <code>deployments/base-sepolia.json</code>. The alarm side already runs on Lasna: see
            Activity and Latency.
          </Notice>
        )}
      </div>

      <LastAlarmTrace />

      <section aria-labelledby="chains" className="flex flex-col gap-6">
        <h2 id="chains" className="font-display text-2xl">
          Three chains, one loop
        </h2>
        <ChainCards />
      </section>

      <section aria-labelledby="health" className="flex flex-col gap-6">
        <div className="flex flex-col gap-2">
          <h2 id="health" className="font-display text-2xl">
            Health
          </h2>
          <p className="max-w-2xl text-[15px] leading-relaxed text-paper/70">
            A Reactive contract with any debt stops executing without an error. Debt is read from the Reactive system
            contract on Lasna and from the callback proxy on Base Sepolia.
          </p>
        </div>
        <HealthPanel />
      </section>
    </div>
  );
}
