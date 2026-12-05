"use client";

import Link from "next/link";
import { useQuery } from "@tanstack/react-query";
import { useId, useState } from "react";
import { type Address, type Hash, type PublicClient, formatUnits, isAddress } from "viem";
import { useConnection, usePublicClient, useReadContracts } from "wagmi";
import { alarmExecutorAbi, alarmReactiveAbi } from "@/config/abis";
import { baseSepolia, chainById, ethereumSepolia, lasna } from "@/config/chains";
import { ALARM_REACTIVE_FROM_BLOCK, BPS, CONTRACTS, EID_X, FAILURE_MODES, LASNA_LOG_RANGE } from "@/config/protocol";
import { addressUrl, shortHex, txUrl } from "@/lib/explorer";
import { getLogsChunked } from "@/lib/logs";
import { priceToUsdc, shortDecimal } from "@/lib/price";
import { useTokenState } from "@/lib/useTokenState";
import { useTx } from "@/lib/useTx";
import { SourceLink } from "./SourceLink";
import { TxStatus } from "./TxStatus";
import { Button, Empty, Facts, Field, Notice, Panel, ReadError, Reading, inputClass } from "./ui";

/** `AlarmExecutor.Status`, in enum order. */
const STATUS = ["Not registered", "Armed", "Partly exited", "Exited"] as const;
/** `AlarmReactive.PHASE_*`. */
const PHASE = ["Idle", "Alarm exit running", "Confirmation exit running"] as const;

/** My protection (PRD.md §9): one card per token, everything read live for the connected wallet. */
export function ProtectionPanel() {
  const id = useId();
  const { address: user } = useConnection();
  const [extra, setExtra] = useState("");
  const tokens = [CONTRACTS.demoOftBase, isAddress(extra) ? (extra as Address) : null].filter(
    (t, i, all): t is Address => Boolean(t) && all.findIndex((o) => o?.toLowerCase() === t!.toLowerCase()) === i,
  );

  if (!user) return <Empty>Connect a wallet to see the tokens it protects.</Empty>;

  return (
    <div className="flex flex-col gap-8">
      {CONTRACTS.alarmExecutor ? null : (
        <Notice>
          <span className="font-semibold">AlarmExecutor is not deployed yet,</span> so no wallet is registered. Balances
          and the token&apos;s live trust settings below are real reads; registration status appears once the executor is
          live.
        </Notice>
      )}
      {tokens.map((token) => (
        <TokenCard key={token} token={token} user={user} />
      ))}
      <div className="max-w-xl">
        <Field label="Check another token on Base Sepolia" htmlFor={`${id}-extra`} error={extra && !isAddress(extra) ? "Not an address." : null}>
          <input
            id={`${id}-extra`}
            value={extra}
            onChange={(e) => setExtra(e.target.value.trim())}
            spellCheck={false}
            placeholder="0x…"
            className={`${inputClass} font-mono`}
          />
        </Field>
      </div>
    </div>
  );
}

function TokenCard({ token, user }: { token: Address; user: Address }) {
  const t = useTokenState(token, user);
  const executor = CONTRACTS.alarmExecutor;
  const reactive = CONTRACTS.alarmReactive;

  const state = useReadContracts({
    allowFailure: true,
    query: { refetchInterval: 15_000 },
    contracts: [
      { chainId: baseSepolia.id, address: executor ?? token, abi: alarmExecutorAbi, functionName: "positions", args: [token, user] },
      { chainId: lasna.id, address: reactive ?? token, abi: alarmReactiveAbi, functionName: "pairs", args: [token] },
      {
        chainId: lasna.id,
        address: reactive ?? token,
        abi: alarmReactiveAbi,
        functionName: "peerBaseline",
        args: [BigInt(baseSepolia.id), token, EID_X],
      },
      { chainId: lasna.id, address: reactive ?? token, abi: alarmReactiveAbi, functionName: "delegateBaseline", args: [BigInt(baseSepolia.id), token] },
      { chainId: lasna.id, address: reactive ?? token, abi: alarmReactiveAbi, functionName: "exitRun", args: [token] },
    ],
  });

  const unregisterTx = useTx();
  const rearmTx = useTx();
  const pairForExpansion = state.data?.[1]?.status === "success" ? (state.data[1].result as readonly [Address, number, number, Address, boolean]) : undefined;
  const expansions = useExpansions(token, pairForExpansion);

  if (t.reads.isPending) return <Reading />;
  if (t.reads.isError) return <ReadError error={t.reads.error} />;
  if (!t.isOft) return <Notice>{shortHex(token)} is not a LayerZero OFT on Base Sepolia.</Notice>;

  const pick = <T,>(i: number): T | undefined => {
    const r = state.data?.[i];
    return r?.status === "success" ? (r.result as T) : undefined;
  };
  const position = executor ? pick<readonly [number, number, number, number, bigint]>(0) : undefined;
  const pair = reactive ? pick<readonly [Address, number, number, Address, boolean]>(1) : undefined;
  const peerBase = reactive ? pick<readonly [`0x${string}`, boolean]>(2) : undefined;
  const delegateBase = reactive ? pick<readonly [Address, boolean]>(3) : undefined;
  const run = reactive ? pick<readonly [number, number, boolean]>(4) : undefined;

  const dec = t.decimals ?? 18;
  const fmt = (v: bigint) => `${shortDecimal(formatUnits(v, dec))} ${t.symbol}`;
  const status = position ? position[3] : 0;
  const covered = t.balance !== undefined && t.allowance !== undefined ? (t.allowance < t.balance ? t.allowance : t.balance) : undefined;
  const tracked = pair ? !/^0x0+$/.test(pair[0]) : false;
  const peerChanged = peerBase?.[1] && t.peerX ? peerBase[0].toLowerCase() !== t.peerX.toLowerCase() : false;
  const delegateChanged = delegateBase?.[1] && t.delegate ? delegateBase[0].toLowerCase() !== t.delegate.toLowerCase() : false;

  async function unregister() {
    if (!executor) return;
    await unregisterTx.send(baseSepolia.id, { address: executor, abi: alarmExecutorAbi, functionName: "unregister", args: [token] });
    void state.refetch();
  }

  /** `updateSettings` with the settings already on chain: it re-arms an exited position and changes nothing else. */
  async function rearm() {
    if (!executor || !position) return;
    await rearmTx.send(baseSepolia.id, {
      address: executor,
      abi: alarmExecutorAbi,
      functionName: "updateSettings",
      args: [token, position[0], position[1], position[2], position[4]],
    });
    void state.refetch();
  }

  return (
    <Panel
      title={t.symbol ?? shortHex(token)}
      aside={
        <span className="flex flex-wrap items-center gap-2">
          {expansions.length > 0 ? (
            <span className="rounded-md bg-alarm px-2.5 py-1 text-sm font-semibold text-paper">Expansion?</span>
          ) : null}
        <span
          className={`rounded-md px-2.5 py-1 text-sm font-semibold ${
            status === 1 ? "bg-paper text-ink" : status >= 2 ? "bg-alarm text-ink" : "border border-paper/30 text-paper/80"
          }`}
        >
          {executor ? STATUS[status] : "Executor not deployed"}
        </span>
        </span>
      }
      description={
        <span className="break-all">
          <SourceLink href={addressUrl(baseSepolia.id, token)} mono>
            {token}
          </SourceLink>
        </span>
      }
    >
      <div className="grid gap-10 lg:grid-cols-2">
        <div className="flex flex-col gap-5">
          <h3 className="font-semibold">Your position</h3>
          {covered !== undefined && t.balance !== undefined && t.balance > BigInt(0) ? (
            <div>
              <p className="font-display text-[clamp(1.75rem,3vw,2.5rem)] leading-none tabular-nums">
                {shortDecimal(formatUnits(covered, dec))} <span className="text-paper/60">of</span> {fmt(t.balance)}
              </p>
              <p className="mt-2 text-sm text-paper/70">protected: the smaller of your balance and your allowance to the executor.</p>
              <div className="mt-4 h-1.5 overflow-hidden rounded-full bg-paper/15" aria-hidden="true">
                <div className="h-full bg-paper" style={{ width: `${Number((covered * BigInt(1000)) / t.balance) / 10}%` }} />
              </div>
            </div>
          ) : null}
          <Facts
            rows={[
              ["Balance", t.balance !== undefined ? fmt(t.balance) : "—"],
              ["Allowance", t.allowance !== undefined ? fmt(t.allowance) : executor ? "—" : "No executor to approve yet"],
              ...(position && status !== 0
                ? ([
                    ["Portion on alarm", `${position[0] / (BPS / 100)}%`],
                    ["Slippage", `${position[1] / (BPS / 100)}%`],
                    ["If the first sell fails", FAILURE_MODES[position[2]]?.label ?? `mode ${position[2]}`],
                    ["Floor price", position[4] > BigInt(0) ? `${shortDecimal(priceToUsdc(position[4], dec))} USDC` : "None"],
                  ] as [string, string][])
                : []),
            ]}
          />
          {executor && status >= 2 && position ? (
            <div className="flex flex-col gap-2">
              <Notice>
                The exit has run, so this position is no longer armed. Re-arming keeps your settings above.
                {t.allowance === BigInt(0) ? (
                  <>
                    {" "}
                    Your allowance is 0, so approve the executor again first, on{" "}
                    <Link href="/dashboard/register" className="underline underline-offset-4">
                      Register
                    </Link>
                    .
                  </>
                ) : null}
              </Notice>
              <Button size="sm" className="self-start" disabled={rearmTx.busy} onClick={rearm}>
                {rearmTx.busy ? "Re-arming…" : "Re-arm protection"}
              </Button>
              <TxStatus state={rearmTx.state} chainId={baseSepolia.id} done="Re-armed." />
            </div>
          ) : null}
          {executor && status !== 0 ? (
            <div className="flex flex-col gap-2">
              <Button tone="quiet" size="sm" className="self-start" disabled={unregisterTx.busy} onClick={unregister}>
                {unregisterTx.busy ? "Stopping…" : "Stop protection"}
              </Button>
              <TxStatus state={unregisterTx.state} chainId={baseSepolia.id} done="Unregistered." />
            </div>
          ) : executor ? (
            <Link href="/dashboard/register" className="self-start text-sm font-semibold text-alarm underline underline-offset-4">
              Register this token
            </Link>
          ) : null}
        </div>

        <div className="flex flex-col gap-5">
          <h3 className="font-semibold">Trust settings: baseline vs now</h3>
          {!reactive ? (
            <Empty>AlarmReactive is not deployed.</Empty>
          ) : state.isPending ? (
            <Reading what="Reading AlarmReactive on Lasna…" />
          ) : (
            <>
              {expansions.map((e) => (
                <Notice key={e.hash}>
                  A peer was set for EID {e.eid} on {chainById(e.chainId)?.name ?? `chain ${e.chainId}`}, a chain with no
                  baseline, so AlarmReactive raised an alarm (
                  <SourceLink href={txUrl(lasna.id, e.hash)} mono>
                    {shortHex(e.hash)}
                  </SourceLink>
                  ). If the issuer added that chain on purpose, it was a false alarm:{" "}
                  <Link href="/dashboard/reenter" className="underline underline-offset-4">
                    buy back on Re-enter
                  </Link>
                  .
                </Notice>
              ))}
              {peerChanged || delegateChanged ? (
                <Notice tone="alarm">The token&apos;s trust settings differ from the baseline AlarmReactive recorded.</Notice>
              ) : null}
              <Facts
                rows={[
                  ["Watched by AlarmReactive", tracked ? "Yes" : "Not tracked yet"],
                  [
                    `Peer for EID ${EID_X}, now`,
                    t.tokenX ? (
                      <SourceLink key="pn" href={addressUrl(ethereumSepolia.id, t.tokenX)} mono>
                        {shortHex(t.tokenX)}
                      </SourceLink>
                    ) : (
                      "—"
                    ),
                  ],
                  ["Peer baseline", peerBase?.[1] ? <Hex key="pb" value={`0x${peerBase[0].slice(-40)}`} changed={peerChanged} /> : "None recorded"],
                  [
                    "Delegate, now",
                    t.delegate ? (
                      <SourceLink key="dn" href={addressUrl(baseSepolia.id, t.delegate)} mono>
                        {shortHex(t.delegate)}
                      </SourceLink>
                    ) : (
                      "—"
                    ),
                  ],
                  ["Delegate baseline", delegateBase?.[1] ? <Hex key="db" value={delegateBase[0]} changed={delegateChanged} /> : "None recorded"],
                  ["Exit run", run ? PHASE[run[0]] ?? `phase ${run[0]}` : "—"],
                ]}
              />
              <p className="text-sm leading-relaxed text-paper/60">
                Baselines are read from{" "}
                <SourceLink href={addressUrl(lasna.id, reactive)} mono>
                  AlarmReactive {shortHex(reactive)}
                </SourceLink>{" "}
                on Lasna.
              </p>
            </>
          )}
        </div>
      </div>
    </Panel>
  );
}

function Hex({ value, changed }: { value: string; changed: boolean }) {
  return (
    <span className={changed ? "font-semibold text-alarm" : undefined}>
      <span className="font-mono" title={value}>
        {shortHex(value)}
      </span>
      {changed ? " · changed" : " · matches"}
    </span>
  );
}

type Expansion = { chainId: number; eid: number; hash: Hash };

/**
 * "Expansion?" (PRD.md §9, §17): a peer set for an EID that is not the token's own pair. AlarmReactive alarms on any
 * peer with no baseline (M4) and arms S2 for that EID, so its `S2Armed` events say which EID it was. On Base the pair
 * EID is `eidX`; on chain X it is `eidBase`. Any other EID is a new chain: an attack, or the issuer expanding.
 */
function useExpansions(token: Address, pair: readonly [Address, number, number, Address, boolean] | undefined): Expansion[] {
  const client = usePublicClient({ chainId: lasna.id });
  const reactive = CONTRACTS.alarmReactive;
  const query = useQuery({
    queryKey: ["expansions", reactive, token],
    enabled: Boolean(client && reactive && pair),
    refetchInterval: 60_000,
    queryFn: async (): Promise<Expansion[]> => {
      const [, eidBase, eidX] = pair!;
      const latest = await client!.getBlockNumber();
      const logs = await getLogsChunked(client! as unknown as PublicClient, {
        address: reactive!,
        events: alarmReactiveAbi.filter((i) => i.type === "event" && i.name === "S2Armed"),
        fromBlock: ALARM_REACTIVE_FROM_BLOCK,
        toBlock: latest,
        window: LASNA_LOG_RANGE,
      });
      return logs.flatMap((log) => {
        if (log.eventName !== "S2Armed" || !log.transactionHash) return [];
        if (log.args.baseToken?.toLowerCase() !== token.toLowerCase()) return [];
        const chainId = Number(log.args.chainId);
        const eid = Number(log.args.srcEid);
        const own = chainId === baseSepolia.id ? eidX : eidBase;
        return eid === own ? [] : [{ chainId, eid, hash: log.transactionHash }];
      });
    },
  });
  return query.data ?? [];
}
