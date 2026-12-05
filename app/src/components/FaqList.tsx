"use client";

import { useId, useState } from "react";
import { Plus } from "lucide-react";

export type Faq = { q: string; a: string };

/**
 * The questions as a list of cards; one is open at a time and the first starts open. An open card lifts a little,
 * its toggle fills orange and turns from plus to cross, and its answer slides open in an inner panel. Answers stay in
 * the page while closed (inert), so search and find-in-page still see them.
 *
 * Pattern adapted from Watermelon UI's "faq-2" (MIT, github.com/WatermelonCorp/watermellon-registry), rewritten
 * without its Radix accordion dependency and set in the nothief palette.
 */
export function FaqList({ items }: { items: Faq[] }) {
  const [open, setOpen] = useState<number | null>(0);
  const base = useId();

  return (
    <ul className="flex flex-1 flex-col gap-3">
      {items.map((f, i) => {
        const on = open === i;
        const panel = `${base}-a${i}`;
        return (
          <li
            key={f.q}
            data-open={on || undefined}
            className="rounded-[22px] border border-paper/15 bg-paper/[0.03] transition-[background-color,border-color,transform] duration-300 hover:bg-paper/[0.06] data-[open]:-translate-y-0.5 data-[open]:border-paper/35 data-[open]:bg-paper/[0.07] motion-reduce:transition-none"
          >
            <h3>
              <button
                type="button"
                aria-expanded={on}
                aria-controls={panel}
                onClick={() => setOpen(on ? null : i)}
                className="group flex w-full items-center gap-5 px-6 py-5 text-left md:px-7"
              >
                <span className="font-display text-[13px] text-paper/45">{String(i + 1).padStart(2, "0")}</span>
                <span
                  className={`flex-1 text-[19px] font-semibold leading-snug transition-colors duration-200 md:text-[21px] ${on ? "text-paper" : "text-paper/75 group-hover:text-paper"}`}
                >
                  {f.q}
                </span>
                <span
                  aria-hidden="true"
                  className={`flex size-9 shrink-0 items-center justify-center rounded-full transition-[background-color,color,rotate] duration-300 motion-reduce:transition-none ${on ? "rotate-45 bg-alarm text-ink" : "bg-paper/10 text-paper group-hover:bg-paper/20"}`}
                >
                  <Plus className="size-4" strokeWidth={2.5} />
                </span>
              </button>
            </h3>
            <div
              id={panel}
              inert={!on}
              className={`grid transition-[grid-template-rows] duration-400 ease-[cubic-bezier(0.22,1,0.36,1)] motion-reduce:transition-none ${on ? "grid-rows-[1fr]" : "grid-rows-[0fr]"}`}
            >
              <div className="overflow-hidden">
                <p className="mx-3 mb-3 rounded-2xl bg-paper/[0.06] px-5 py-4 text-base leading-[1.6] text-paper/85 md:mx-4 md:mb-4 md:px-6">
                  {f.a}
                </p>
              </div>
            </div>
          </li>
        );
      })}
    </ul>
  );
}
