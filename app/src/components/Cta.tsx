import type { ReactNode } from "react";

type Props = {
  href: string | null;
  tone: "alarm" | "paper" | "ink";
  children: ReactNode;
  className?: string;
};

const TONES = {
  alarm: "bg-alarm text-ink",
  paper: "bg-paper text-ink",
  ink: "bg-ink text-paper",
};

/** Hover on a live link: alarm buttons glow softly in their own orange, the others dim a little. */
const HOVERS = {
  alarm: "hover:shadow-[0_0_18px_2px_color-mix(in_srgb,var(--color-alarm)_55%,transparent)] hover:brightness-105",
  paper: "hover:opacity-85",
  ink: "hover:opacity-85",
};

/** A button-styled link. With no target yet it keeps its look but is not a link (aria-disabled, "Not live yet"). */
export function Cta({ href, tone, children, className = "" }: Props) {
  const base = `inline-flex items-center rounded-lg px-6 py-4 text-base font-semibold ${TONES[tone]} ${className}`;
  if (!href) {
    return (
      <span aria-disabled="true" title="Not live yet" className={`${base} cursor-not-allowed`}>
        {children}
      </span>
    );
  }
  const external = href.startsWith("http");
  return (
    <a
      href={href}
      className={`${base} transition-[opacity,box-shadow,filter] duration-300 motion-reduce:transition-none ${HOVERS[tone]}`}
      {...(external ? { target: "_blank", rel: "noreferrer" } : {})}
    >
      {children}
    </a>
  );
}
