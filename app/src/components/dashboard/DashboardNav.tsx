"use client";

import Link from "next/link";
import { usePathname } from "next/navigation";
import { useEffect, useRef } from "react";

const ITEMS = [
  { href: "/dashboard", label: "Overview" },
  { href: "/dashboard/register", label: "Register" },
  { href: "/dashboard/protection", label: "My protection" },
  { href: "/dashboard/activity", label: "Activity" },
  { href: "/dashboard/latency", label: "Latency" },
  { href: "/dashboard/reenter", label: "Re-enter" },
] as const;

/** Screen tabs (PRD.md §9). The self-serve drill (M13) is built last, so it is listed but not a link yet. */
export function DashboardNav() {
  const pathname = usePathname();
  const nav = useRef<HTMLElement>(null);

  // On phones the tabs scroll sideways: keep the current one in view. Only the tab bar scrolls, never the page.
  useEffect(() => {
    const bar = nav.current;
    const active = bar?.querySelector<HTMLElement>("[aria-current=page]");
    if (!bar || !active || bar.scrollWidth <= bar.clientWidth) return;
    const tab = active.getBoundingClientRect();
    const box = bar.getBoundingClientRect();
    bar.scrollLeft += tab.left - box.left - (box.width - tab.width) / 2;
  }, [pathname]);

  return (
    <nav ref={nav} aria-label="Dashboard" className="-mx-6 overflow-x-auto px-6 md:mx-0 md:px-0 lg:flex lg:justify-center-safe [scrollbar-width:none] [&::-webkit-scrollbar]:hidden">
      <ul className="flex w-max items-center gap-1 rounded-[30px] border border-paper/60 p-1">
        {ITEMS.map((item) => {
          const active = pathname === item.href;
          return (
            <li key={item.href}>
              <Link
                href={item.href}
                aria-current={active ? "page" : undefined}
                className={`block whitespace-nowrap rounded-full px-4 py-2 text-sm lg:px-3 2xl:px-4 font-medium transition-colors ${
                  active ? "bg-paper text-ink" : "text-paper/80 hover:text-paper"
                }`}
              >
                {item.label}
              </Link>
            </li>
          );
        })}
        <li>
          <span
            aria-disabled="true"
            title="Not live yet"
            className="block cursor-not-allowed whitespace-nowrap rounded-full px-4 py-2 text-sm lg:px-3 2xl:px-4 font-medium text-paper/40"
          >
            Drill
          </span>
        </li>
      </ul>
    </nav>
  );
}
