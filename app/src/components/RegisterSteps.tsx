"use client";

import { useEffect, useRef, useState, type ComponentType } from "react";
import { Coins, ShieldCheck, SlidersHorizontal, Wallet } from "lucide-react";

export type RegisterStep = { head: string; desc: string; chips: string[] };

/** One icon per step, in order: connect, pick the token, set the rules, approve and register. */
const ICONS: ComponentType<{ className?: string; strokeWidth?: number }>[] = [Wallet, Coins, SlidersHorizontal, ShieldCheck];

/** How long each step stays up before the deck moves on, in seconds (globals.css `.step-timer`). */
export const STEP_SECONDS = 5;

/**
 * The four registration steps as a deck: a row of tabs with a timer bar, and one large card for the step on show.
 * The card's icon and text swap in on each change. It moves on by itself and pauses while the pointer or focus is
 * on it; with reduced motion it stays put and the tabs choose the step.
 *
 * Pattern adapted from Watermelon UI's "feature-tour" (MIT, github.com/WatermelonCorp/watermellon-registry),
 * rewritten in CSS without its `motion` dependency and set in the nothief palette.
 */
export function RegisterSteps({ steps }: { steps: RegisterStep[] }) {
  const [active, setActive] = useState(0);
  const [inView, setInView] = useState(false);
  const deck = useRef<HTMLDivElement>(null);

  // the timer only runs while the deck is on screen, so a reader arrives at step 01, not somewhere in the middle
  useEffect(() => {
    const el = deck.current;
    if (!el) return;
    const io = new IntersectionObserver(([e]) => setInView(e.isIntersecting), { threshold: 0.4 });
    io.observe(el);
    return () => io.disconnect();
  }, []);
  const Icon = ICONS[active];

  return (
    <div ref={deck} data-paused={!inView || undefined} className="step-deck flex flex-1 flex-col gap-5">
      <div role="tablist" aria-label="Registration steps" className="grid grid-cols-2 gap-3 sm:grid-cols-4">
        {steps.map((s, i) => {
          const on = i === active;
          return (
            <button
              key={s.head}
              type="button"
              role="tab"
              id={`register-tab-${i}`}
              aria-selected={on}
              aria-controls="register-panel"
              onClick={() => setActive(i)}
              className={`flex flex-col items-start gap-3 rounded-2xl px-1 pt-1 text-left transition-opacity duration-300 ${on ? "opacity-100" : "opacity-45 hover:opacity-80"}`}
            >
              <span className="relative block h-1 w-full overflow-hidden rounded-full bg-ink/15">
                {i < active && <span className="absolute inset-0 bg-ink" />}
                {on && (
                  <span
                    key={active}
                    className="step-timer absolute inset-0 origin-left bg-alarm"
                    style={{ animationDuration: `${STEP_SECONDS}s` }}
                    onAnimationEnd={() => setActive((active + 1) % steps.length)}
                  />
                )}
              </span>
              <span className="text-[13px] font-medium">{String(i + 1).padStart(2, "0")}</span>
              <span className="font-display text-[19px] leading-tight">{s.head}</span>
            </button>
          );
        })}
      </div>

      <div
        id="register-panel"
        role="tabpanel"
        aria-labelledby={`register-tab-${active}`}
        className="relative flex flex-col justify-between gap-10 overflow-hidden rounded-[34px] bg-ink p-8 text-paper md:p-12"
      >
        {/* the step number, huge and faint, behind the content */}
        <span
          key={`n-${active}`}
          aria-hidden="true"
          className="step-in pointer-events-none absolute -right-4 -top-10 font-display text-[16rem] leading-none text-paper/[0.06] select-none"
        >
          {String(active + 1).padStart(2, "0")}
        </span>

        <div key={`i-${active}`} className="step-icon-in flex size-20 items-center justify-center rounded-3xl bg-alarm">
          <Icon className="size-9 text-ink" strokeWidth={2.2} />
        </div>

        {/* Every step's text sits in the same grid cell, the others hidden, so the card is always as tall as the
            longest step and the page below never jumps when the deck moves on. */}
        <div className="relative grid">
          {steps.map((s, i) => (
            <div
              key={i === active ? `t-${active}` : s.head}
              aria-hidden={i !== active}
              className={`col-start-1 row-start-1 flex flex-col gap-4 ${i === active ? "step-in" : "invisible"}`}
            >
              <h3 className="font-display text-[clamp(2.25rem,4vw,3.25rem)] leading-tight">{s.head}</h3>
              <p className="max-w-[46ch] text-[17px] leading-[1.55] text-paper/75">{s.desc}</p>
              <ul className="flex flex-wrap gap-2 pt-2">
                {s.chips.map((c) => (
                  <li key={c} className="rounded-full border border-paper/25 px-3.5 py-1.5 text-[13px] font-medium">
                    {c}
                  </li>
                ))}
              </ul>
            </div>
          ))}
        </div>
      </div>
    </div>
  );
}
