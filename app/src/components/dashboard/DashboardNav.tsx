"use client";

import gsap from "gsap";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { useLayoutEffect, useRef } from "react";
import { DASHBOARD_NAV } from "@/config/dashboardNav";

/**
 * Screen tabs (PRD.md §9) for wide screens; phones use the menu in `MobileMenu`. The white pill under the current tab
 * slides to the next one when the page changes (gsap), so the bar reads as one object that moves, not seven that flip.
 */
export function DashboardNav() {
  const pathname = usePathname();
  const list = useRef<HTMLUListElement>(null);
  const pill = useRef<HTMLSpanElement>(null);
  const placed = useRef(false);

  useLayoutEffect(() => {
    const ul = list.current;
    const el = pill.current;
    if (!ul || !el) return;

    const target = () => {
      const active = ul.querySelector<HTMLElement>("[aria-current=page]");
      if (!active) return null;
      const box = ul.getBoundingClientRect();
      const tab = active.getBoundingClientRect();
      return { x: tab.left - box.left, width: tab.width };
    };

    const to = target();
    if (!to) {
      gsap.set(el, { autoAlpha: 0 });
      return;
    }
    const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    if (!placed.current || reduced) {
      gsap.set(el, { ...to, autoAlpha: 1 });
      placed.current = true;
    } else {
      gsap.to(el, { ...to, autoAlpha: 1, duration: 0.55, ease: "power3.out", overwrite: true });
    }

    // Keep the pill on its tab when the bar is resized.
    const ro = new ResizeObserver(() => {
      const now = target();
      if (now) gsap.set(el, now);
    });
    ro.observe(ul);
    return () => ro.disconnect();
  }, [pathname]);

  return (
    <nav aria-label="Dashboard" className="hidden min-[1100px]:flex min-[1100px]:justify-center">
      <ul ref={list} className="relative flex w-max items-center gap-1 rounded-[30px] border border-paper/60 p-1">
        <span
          ref={pill}
          aria-hidden="true"
          className="pointer-events-none absolute bottom-1 left-0 top-1 rounded-full bg-paper opacity-0"
        />
        {DASHBOARD_NAV.map((item) => {
          const active = pathname === item.href;
          return (
            <li key={item.href} className="relative z-10">
              <Link
                href={item.href}
                aria-current={active ? "page" : undefined}
                className={`block whitespace-nowrap rounded-full px-3 py-2 text-sm font-medium transition-colors duration-300 2xl:px-4 ${
                  active ? "text-ink" : "text-paper/80 hover:text-paper"
                }`}
              >
                {item.label}
              </Link>
            </li>
          );
        })}
      </ul>
    </nav>
  );
}
