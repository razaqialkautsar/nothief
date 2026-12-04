import type { Metadata } from "next";
import Link from "next/link";
import { ConnectWallet } from "@/components/dashboard/ConnectWallet";
import { DashboardNav } from "@/components/dashboard/DashboardNav";
import { NetworkGuard } from "@/components/dashboard/NetworkGuard";
import { Providers } from "@/components/dashboard/Providers";
import { Wordmark } from "@/components/Wordmark";

export const metadata: Metadata = {
  title: "Dashboard · nothief",
  description: "nothief dashboard on testnet. Every number is read on-chain and links to its source.",
};

export default function DashboardLayout({ children }: LayoutProps<"/dashboard">) {
  return (
    <Providers>
      <div className="dash min-h-svh">
        <header className="border-b border-paper/15">
          {/* One bar: wordmark, screen tabs, wallet. Below lg the tabs drop to their own scrolling row. */}
          <div className="mx-auto flex max-w-7xl flex-wrap items-center justify-between gap-x-6 gap-y-4 px-6 py-4 md:px-12 lg:flex-nowrap">
            <Link href="/" aria-label="nothief home" className="flex-none text-paper">
              <Wordmark className="block h-6 w-auto" />
            </Link>
            <div className="order-last w-full min-w-0 lg:order-none lg:w-auto lg:flex-1">
              <DashboardNav />
            </div>
            <ConnectWallet />
          </div>
        </header>
        <NetworkGuard />
        <main className="mx-auto max-w-7xl px-6 pb-24 pt-12 md:px-12 md:pt-16">{children}</main>
      </div>
    </Providers>
  );
}
