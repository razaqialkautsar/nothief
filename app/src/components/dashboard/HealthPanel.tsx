"use client";

import type { Address } from "viem";
import { formatEther } from "viem";
import { useBalance, useBlockNumber, useReadContracts } from "wagmi";
import { chainLookFor } from "@/config/chainLook";
import { chainById } from "@/config/chains";
import { deployedAddress } from "@/config/deployments";
import { HEALTH_TARGETS, type HealthTarget, payerAbi } from "@/config/health";
import { addressUrl, blockUrl, shortHex } from "@/lib/explorer";
import { SourceLink } from "./SourceLink";

export function HealthPanel() {
  const protection = HEALTH_TARGETS.filter((t) => t.kind === "protection");
  const gates = HEALTH_TARGETS.filter((t) => t.kind === "gate");
  return (
    <div className="flex flex-col gap-6">
      <div className="grid gap-4 md:grid-cols-2">
        {protection.map((target) => (
          <HealthCard key={`${target.chainId}-${target.name}`} target={target} />
        ))}
      </div>
      {/* Gate experiments are not in the protection loop: listed for the record, closed by default. */}
      <details className="group rounded-2xl border border-paper/15">
        <summary className="flex cursor-pointer list-none items-center justify-between gap-4 px-5 py-4 text-[15px]">
          <span>
            <span className="font-semibold">Gate experiments</span>
            <span className="ml-3 text-paper/60">{gates.map((g) => g.name).join(", ")}</span>
          </span>
          <span className="text-sm text-paper/60 group-open:hidden">Show</span>
          <span className="hidden text-sm text-paper/60 group-open:inline">Hide</span>
        </summary>
        <div className="grid gap-4 border-t border-paper/15 p-4 md:grid-cols-2 xl:grid-cols-3">
          {gates.map((target) => (
            <HealthCard key={`${target.chainId}-${target.name}`} target={target} />
          ))}
        </div>
      </details>
    </div>
  );
}

function HealthCard({ target }: { target: HealthTarget }) {
  const address = deployedAddress(target.chainId, target.name);
  const chain = chainById(target.chainId);
  const look = chainLookFor(target.chainId);

  return (
    // Same card as the chain cards: the chain's orange, white text, its logo silhouette top right (DESIGN.md §10).
    <article
      style={{ backgroundColor: look?.fill }}
      className={`relative flex flex-col overflow-hidden rounded-2xl p-5 text-paper ${look ? "" : "border border-paper/15"}`}
    >
      {look ? (
        // eslint-disable-next-line @next/next/no-img-element
        <img
          src={look.logo}
          alt={look.logoAlt}
          width={40}
          height={40}
          className="pointer-events-none absolute right-5 top-5 size-10 object-contain"
        />
      ) : null}
      <header className="flex flex-col gap-1 pr-14">
        <span className="text-[13px] font-medium">{chain?.name}</span>
        <h3 className="font-display text-xl">{target.name}</h3>
      </header>
      {target.kind === "gate" ? <p className="mt-1 text-xs text-paper/85">Gate experiment, not part of the protection loop</p> : null}
      {address ? (
        <DeployedHealth target={target} address={address} />
      ) : (
        <p className="mt-4 text-sm text-paper/85">Not deployed yet. No data yet.</p>
      )}
    </article>
  );
}

function DeployedHealth({ target, address }: { target: HealthTarget; address: Address }) {
  const chain = chainById(target.chainId);
  const symbol = chain?.nativeCurrency.symbol ?? "";
  const block = useBlockNumber({ chainId: target.chainId });
  const blockNumber = block.data;
  const enabled = blockNumber !== undefined;

  const reads = useReadContracts({
    contracts: [
      { address: target.payer, abi: payerAbi, functionName: "debt", args: [address], chainId: target.chainId },
      { address: target.payer, abi: payerAbi, functionName: "reserves", args: [address], chainId: target.chainId },
    ],
    blockNumber,
    query: { enabled },
  });
  const balance = useBalance({ address, chainId: target.chainId, blockNumber, query: { enabled } });

  const debt = reads.data?.[0];
  const reserves = reads.data?.[1];
  const loading = block.isPending || reads.isPending || balance.isPending;
  const failed = block.isError || reads.isError || debt?.status === "failure";
  const payerUrl = addressUrl(target.chainId, target.payer);

  function refresh() {
    void block.refetch();
    void reads.refetch();
    void balance.refetch();
  }

  return (
    <div className="mt-4 text-sm">
      <p>
        <SourceLink href={addressUrl(target.chainId, address)} mono>
          {shortHex(address)}
        </SourceLink>
      </p>

      <Status loading={loading} failed={failed} debt={debt?.status === "success" ? debt.result : undefined} />

      <dl className="mt-4 grid grid-cols-[auto_1fr] gap-x-4 gap-y-2">
        <dt className="text-paper/85">debt()</dt>
        <dd>
          <Value read={debt} symbol={symbol} href={payerUrl} />
        </dd>
        <dt className="text-paper/85">reserves()</dt>
        <dd>
          <Value read={reserves} symbol={symbol} href={payerUrl} />
        </dd>
        <dt className="text-paper/85">Balance</dt>
        <dd>
          {balance.data ? (
            <SourceLink href={addressUrl(target.chainId, address)} title={`${balance.data.value} wei`}>
              {formatEther(balance.data.value)} {symbol}
            </SourceLink>
          ) : balance.isError ? (
            <span className="font-semibold text-paper underline decoration-wavy">Read failed</span>
          ) : (
            <span className="text-paper/85">Reading…</span>
          )}
        </dd>
      </dl>

      <footer className="mt-4 flex flex-wrap items-center justify-between gap-2 text-xs text-paper/85">
        <span>
          debt() and reserves() read on the {target.payerLabel}
          {blockNumber !== undefined ? (
            <>
              {" "}
              at block <SourceLink href={blockUrl(target.chainId, blockNumber)}>{blockNumber.toString()}</SourceLink>
            </>
          ) : null}
        </span>
        <button
          type="button"
          onClick={refresh}
          className="rounded-lg border border-paper/50 px-3 py-1 text-paper transition-colors hover:bg-paper hover:text-ink"
        >
          Refresh
        </button>
      </footer>
    </div>
  );
}

function Status({ loading, failed, debt }: { loading: boolean; failed: boolean; debt: bigint | undefined }) {
  if (failed) return <p role="alert" className="mt-3 rounded-lg bg-ink px-3 py-2 font-semibold text-paper">Read failed. Health unknown.</p>;
  if (loading || debt === undefined) return <p className="mt-3 text-paper/85">Reading…</p>;
  if (debt > BigInt(0)) {
    return (
      <p role="alert" className="mt-3 rounded-lg bg-ink px-3 py-2 font-semibold text-paper">
        In debt: this contract has stopped executing. Call coverDebt() after funding it.
      </p>
    );
  }
  return <p className="mt-3 font-semibold">No debt</p>;
}

type Read = { status: "success"; result: bigint } | { status: "failure"; error: Error } | undefined;

function Value({ read, symbol, href }: { read: Read; symbol: string; href: string | null }) {
  if (!read) return <span className="text-paper/85">Reading…</span>;
  if (read.status === "failure") return <span className="font-semibold text-paper underline decoration-wavy">Read failed</span>;
  return (
    <SourceLink href={href} title={`${read.result} wei`}>
      {formatEther(read.result)} {symbol}
    </SourceLink>
  );
}
