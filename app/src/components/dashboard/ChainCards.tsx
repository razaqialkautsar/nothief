"use client";

import { useBlockNumber } from "wagmi";
import { type AppChainId, LZ_EID, baseSepolia, ethereumSepolia, lasna } from "@/config/chains";
import { CHAIN_LOOK, type ChainLook } from "@/config/chainLook";
import { deployedAddress } from "@/config/deployments";
import { addressUrl, blockUrl, shortHex } from "@/lib/explorer";

type ChainCard = {
  chainId: AppChainId;
  role: string;
  line: string;
  /** Orange fill, text colour and grey logo silhouette, shared with the landing page (`config/chainLook.ts`). */
  look: ChainLook;
  contracts: { name: string; drill?: boolean }[];
};

const CARDS: readonly ChainCard[] = [
  {
    chainId: ethereumSepolia.id,
    role: "Chain X · the cause",
    line: "A hijack can start here: a peer or delegate change on the token's twin.",
    look: CHAIN_LOOK.ethereumSepolia,
    contracts: [{ name: "BaselineReporter" }, { name: "DemoOFT", drill: true }, { name: "AttackerPeer", drill: true }],
  },
  {
    chainId: lasna.id,
    role: "Reactive Lasna · the check",
    line: "AlarmReactive compares every trust event with its baseline. No bot, no server.",
    look: CHAIN_LOOK.lasna,
    contracts: [{ name: "AlarmReactive" }],
  },
  {
    chainId: baseSepolia.id,
    role: "Base Sepolia · the exit",
    line: "AlarmExecutor swaps registered holders' tokens to USDC, paid to their own wallets.",
    look: CHAIN_LOOK.baseSepolia,
    contracts: [
      { name: "AlarmExecutor" },
      { name: "DemoOFT", drill: true },
      { name: "UniswapV3Pool_DemoOFT_USDC_3000", drill: true },
    ],
  },
];

const LINKS = ["event", "callback"];

/** The three chains of the loop, in the order a hijack travels: cause, check, exit. Live block heights. */
export function ChainCards() {
  return (
    <div className="flex flex-col items-stretch lg:flex-row">
      {CARDS.map((card, i) => (
        <div key={card.chainId} className="contents">
          {i > 0 ? <Rail label={LINKS[i - 1]} index={i - 1} /> : null}
          <Card card={card} />
        </div>
      ))}
    </div>
  );
}

function Rail({ label, index }: { label: string; index: number }) {
  const lit = index === LINKS.length - 1;
  return (
    <div
      aria-hidden="true"
      className={`flex items-center justify-center gap-3 py-2 lg:w-[88px] lg:flex-none lg:flex-col lg:gap-2 lg:py-0 ${lit ? "text-alarm" : "text-paper/60"}`}
    >
      <span className="order-2 text-[13px] lg:order-1">{label}</span>
      {/* Still on purpose: the dashboard only moves what is live. The landing keeps the flowing rail. */}
      <span className="rail order-1 animate-none lg:order-2" />
    </div>
  );
}

function Card({ card }: { card: ChainCard }) {
  const block = useBlockNumber({ chainId: card.chainId, query: { refetchInterval: 12_000 } });
  const dark = card.look.text === "ink";
  const text = dark ? "text-ink" : "text-paper";
  const line = dark ? "border-ink/25" : "border-paper/30";
  const chip = dark ? "bg-ink/10" : "bg-paper/15";
  const eid = (LZ_EID as Record<number, number>)[card.chainId];
  const name = { [ethereumSepolia.id]: "Ethereum Sepolia", [lasna.id]: "Reactive Lasna", [baseSepolia.id]: "Base Sepolia" }[
    card.chainId
  ];

  return (
    <article
      style={{ backgroundColor: card.look.fill }}
      className={`relative flex flex-1 flex-col gap-5 overflow-hidden rounded-2xl p-6 ${text}`}
    >
      {/* eslint-disable-next-line @next/next/no-img-element */}
      <img
        src={card.look.logo}
        alt={card.look.logoAlt}
        width={48}
        height={48}
        className="pointer-events-none absolute right-6 top-6 size-12 object-contain"
      />
      <div className="flex flex-col gap-3 pr-14">
        <span className="text-[13px] font-medium">{card.role}</span>
        <h3 className="font-display text-[28px] leading-none">{name}</h3>
        <div className="flex flex-wrap gap-2 text-[12px]">
          <span className={`rounded-md px-2.5 py-1 ${chip}`}>chain ID {card.chainId}</span>
          {eid ? <span className={`rounded-md px-2.5 py-1 ${chip}`}>LayerZero EID {eid}</span> : null}
          <span className={`rounded-md px-2.5 py-1 tabular-nums ${chip}`}>
            {block.data !== undefined ? (
              <a href={blockUrl(card.chainId, block.data) ?? undefined} target="_blank" rel="noreferrer" className="hover:underline">
                block {block.data.toString()}
              </a>
            ) : block.isError ? (
              "block read failed"
            ) : (
              "reading block…"
            )}
          </span>
        </div>
      </div>

      <p className={`border-t pt-4 text-[15px] leading-normal ${line}`}>{card.line}</p>

      <ul className="mt-auto flex flex-col gap-2 text-sm">
        {card.contracts.map((c) => {
          const address = deployedAddress(card.chainId, c.name);
          const label = c.name.startsWith("UniswapV3Pool") ? "DemoOFT/USDC pool" : c.name;
          return (
            <li key={c.name} className="flex flex-wrap items-baseline justify-between gap-x-3">
              <span className="font-semibold">
                {label}
                {c.drill ? <span className="ml-2 font-normal">· drill</span> : null}
              </span>
              {address ? (
                <a
                  href={addressUrl(card.chainId, address) ?? undefined}
                  target="_blank"
                  rel="noreferrer"
                  title={address}
                  className="font-mono underline decoration-current/40 underline-offset-4 hover:decoration-current"
                >
                  {shortHex(address)}
                </a>
              ) : (
                <span>not deployed yet</span>
              )}
            </li>
          );
        })}
      </ul>
    </article>
  );
}
