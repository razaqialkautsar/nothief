import type { ButtonHTMLAttributes, ReactNode } from "react";

// Dashboard building blocks, in the landing page's world (app/DESIGN.md): ink ground, paper text and 1px paper lines,
// alarm orange for the one action that matters and for alarms. Radii stay at 16px for panels, pills for small controls.

export function PageHeader({ title, children }: { title: string; children?: ReactNode }) {
  return (
    <header className="max-w-3xl">
      <h1 className="font-display text-[clamp(2.25rem,4.4vw,3.5rem)] leading-[1.02]">{title}</h1>
      {children ? <div className="mt-4 text-[17px] leading-relaxed text-paper/80">{children}</div> : null}
    </header>
  );
}

export function Panel({
  title,
  aside,
  description,
  children,
  id,
}: {
  title: string;
  aside?: ReactNode;
  description?: ReactNode;
  children: ReactNode;
  id?: string;
}) {
  return (
    <section aria-labelledby={id} className="rounded-2xl border border-paper/15 p-5 md:p-7">
      <header className="flex flex-wrap items-baseline justify-between gap-x-6 gap-y-2">
        <h2 id={id} className="font-display text-2xl">
          {title}
        </h2>
        {aside}
      </header>
      {description ? <div className="mt-2 max-w-2xl text-[15px] leading-relaxed text-paper/70">{description}</div> : null}
      <div className="mt-6">{children}</div>
    </section>
  );
}

type Tone = "alarm" | "paper" | "quiet";

const BUTTON: Record<Tone, string> = {
  alarm: "bg-alarm text-ink hover:bg-alarm/85",
  paper: "bg-paper text-ink hover:bg-paper/85",
  quiet: "border border-paper/30 text-paper hover:border-paper",
};

export function Button({
  tone = "alarm",
  size = "md",
  className = "",
  ...props
}: ButtonHTMLAttributes<HTMLButtonElement> & { tone?: Tone; size?: "sm" | "md" }) {
  // Radius by size, not a pill everywhere: 8px for small controls, 10px for full buttons.
  const sizing = size === "sm" ? "rounded-lg px-3 py-1.5 text-sm" : "rounded-[10px] px-5 py-3 text-[15px]";
  return (
    <button
      type="button"
      {...props}
      className={`${sizing} font-semibold transition-colors disabled:cursor-not-allowed disabled:opacity-45 ${BUTTON[tone]} ${className}`}
    />
  );
}

/** A message inside a panel. `alarm` is for things that stop protection; `note` for limits the user should know. */
export function Notice({ tone = "note", children }: { tone?: "alarm" | "note" | "ok"; children: ReactNode }) {
  if (tone === "ok") {
    // Nothing to act on: a hairline box with a hollow lamp.
    return (
      <div className="flex gap-3 rounded-lg border border-paper/15 bg-paper/[0.03] px-4 py-3 text-[15px] leading-relaxed text-paper/90">
        <Lamp on={false} className="mt-2" />
        <div className="min-w-0 flex-1">{children}</div>
      </div>
    );
  }
  // Something to read before going on: orange fill, white text. An alarm (stops protection) is also announced.
  return (
    <div
      role={tone === "alarm" ? "alert" : undefined}
      className={`rounded-lg bg-alarm px-4 py-3 text-[15px] leading-relaxed text-paper ${tone === "alarm" ? "font-semibold" : ""}`}
    >
      {children}
    </div>
  );
}

/**
 * The signature: a small alarm lamp. Orange only when something needs attention or is live; otherwise a hollow ring.
 * Used next to alarms, live reads and limits, nowhere as decoration.
 */
export function Lamp({ on, className = "" }: { on: boolean; className?: string }) {
  return (
    <span
      aria-hidden="true"
      className={`inline-block size-2 shrink-0 rounded-full ${on ? "bg-alarm" : "border border-paper/50"} ${className}`}
    />
  );
}

/** Empty state: says what is missing and why, never shows placeholder numbers (CLAUDE.md §2.3). */
export function Empty({ children }: { children: ReactNode }) {
  return (
    <div className="rounded-lg border border-dashed border-paper/25 px-4 py-6 text-[15px] text-paper/70">
      <span className="font-semibold text-paper">No data yet.</span> {children}
    </div>
  );
}

export function Reading({ what = "Reading on-chain…" }: { what?: string }) {
  return <p className="text-[15px] text-paper/60">{what}</p>;
}

export function ReadError({ error }: { error: Error }) {
  return <p className="text-[15px] text-alarm">Read failed: {error.message.split("\n")[0]}</p>;
}

/** Label + control + hint, stacked. */
export function Field({
  label,
  htmlFor,
  hint,
  error,
  children,
}: {
  label: string;
  htmlFor: string;
  hint?: ReactNode;
  error?: string | null;
  children: ReactNode;
}) {
  return (
    <div className="flex flex-col gap-2">
      <label htmlFor={htmlFor} className="text-sm font-medium text-paper">
        {label}
      </label>
      {children}
      {error ? (
        <p className="text-sm text-alarm">{error}</p>
      ) : hint ? (
        <p className="text-sm leading-relaxed text-paper/60">{hint}</p>
      ) : null}
    </div>
  );
}

export const inputClass =
  "w-full rounded-lg border border-paper/25 bg-ink px-3.5 py-2.5 text-[15px] text-paper tabular-nums placeholder:text-paper/40 hover:border-paper/50 focus:border-alarm focus:outline-none";

/** Definition list in two columns: label left, value right. */
export function Facts({ rows }: { rows: [ReactNode, ReactNode][] }) {
  return (
    // Phones: label above value, so long labels never squeeze the value. From sm: two columns.
    <dl className="flex flex-col gap-3 text-[15px] sm:grid sm:grid-cols-[minmax(8rem,auto)_1fr] sm:gap-x-6 sm:gap-y-2.5">
      {rows.map(([label, value], i) => (
        <div key={i} className="flex flex-col gap-0.5 sm:contents">
          <dt className="text-paper/60">{label}</dt>
          <dd className="min-w-0 break-words tabular-nums">{value}</dd>
        </div>
      ))}
    </dl>
  );
}
