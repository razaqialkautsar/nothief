// How each chain card looks, on the landing page and the dashboard alike (app/DESIGN.md §1.3, §10).
// Fill: the lighter half of the orange ramp used in the figures (#EA7600 → #DB6E00 → #C76400), light to dark in loop
// order, so the cards read as one signal travelling cause → check → exit.
// Text: paper on all three (Bayu's call, 3 Dec). Measured with the WCAG formula it is below 4.5:1 for body text:
//   paper on #EA7600 2.96:1 · on #DB6E00 3.38:1 · on #C76400 4.0:1. See DESIGN.md §1.4.
// Logo: a white silhouette with the logo's own shading as pale grey (no colour), made from `app/asset/` into
// `public/img/chains/`.

import { baseSepolia, ethereumSepolia, lasna } from "@/config/chains";

export type ChainLook = { fill: string; text: "ink" | "paper"; logo: string; logoAlt: string };

export const CHAIN_LOOK = {
  ethereumSepolia: { fill: "#EA7600", text: "paper", logo: "/img/chains/ethereum.png", logoAlt: "Ethereum logo" },
  lasna: { fill: "#DB6E00", text: "paper", logo: "/img/chains/reactive.png", logoAlt: "Reactive Network logo" },
  baseSepolia: { fill: "#C76400", text: "paper", logo: "/img/chains/base.png", logoAlt: "Base logo" },
} as const satisfies Record<string, ChainLook>;

const LOOK_BY_CHAIN: Record<number, ChainLook> = {
  [ethereumSepolia.id]: CHAIN_LOOK.ethereumSepolia,
  [lasna.id]: CHAIN_LOOK.lasna,
  [baseSepolia.id]: CHAIN_LOOK.baseSepolia,
};

/** The card look for a chain, for any dashboard card that belongs to one chain. */
export function chainLookFor(chainId: number): ChainLook | undefined {
  return LOOK_BY_CHAIN[chainId];
}
