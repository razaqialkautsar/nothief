import type { AbiEvent, Address, GetLogsReturnType, PublicClient } from "viem";

/**
 * `getLogs` over a long range, split into windows the RPC accepts (Lasna: 30,000 blocks). Windows are read in
 * parallel, a few at a time, and returned in block order.
 */
export async function getLogsChunked<const events extends readonly AbiEvent[]>(
  client: PublicClient,
  params: { address: Address; events: events; fromBlock: bigint; toBlock: bigint; window: bigint },
): Promise<GetLogsReturnType<undefined, events>> {
  const ranges: [bigint, bigint][] = [];
  for (let from = params.fromBlock; from <= params.toBlock; from += params.window) {
    const to = from + params.window - BigInt(1);
    ranges.push([from, to < params.toBlock ? to : params.toBlock]);
  }

  const out: GetLogsReturnType<undefined, events>[] = [];
  const PARALLEL = 4;
  for (let i = 0; i < ranges.length; i += PARALLEL) {
    const batch = await Promise.all(
      ranges.slice(i, i + PARALLEL).map(([fromBlock, toBlock]) =>
        client.getLogs({ address: params.address, events: params.events, fromBlock, toBlock }),
      ),
    );
    out.push(...(batch as GetLogsReturnType<undefined, events>[]));
  }
  return out.flat() as GetLogsReturnType<undefined, events>;
}
