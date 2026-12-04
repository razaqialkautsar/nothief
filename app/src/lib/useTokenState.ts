"use client";

import { type Address, erc20Abi, zeroAddress } from "viem";
import { useReadContracts } from "wagmi";
import { endpointDelegatesAbi, oappAbi, uniswapPoolAbi } from "@/config/abis";
import { LZ_ENDPOINT_V2, baseSepolia } from "@/config/chains";
import { CONTRACTS, EID_X, SWAP_ROUTER_02, USDC } from "@/config/protocol";
import { priceFromSqrtPriceX96 } from "./price";

const chainId = baseSepolia.id;

/**
 * Everything the screens need about one OFT on Base Sepolia, in one multicall at the latest block: ERC-20 data for
 * `user`, its trust settings (peer for chain X, delegate on the endpoint) and the DemoOFT/USDC pool price.
 * The pool is the G6 pool from `deployments/`; only DemoOFT has one.
 */
export function useTokenState(token: Address | null, user: Address | undefined) {
  const spender = CONTRACTS.alarmExecutor ?? zeroAddress;
  const holder = user ?? zeroAddress;
  const address = token ?? zeroAddress;
  const pool = CONTRACTS.demoPool ?? zeroAddress;

  const reads = useReadContracts({
    allowFailure: true,
    query: { enabled: Boolean(token), refetchInterval: 15_000 },
    contracts: [
      { chainId, address, abi: erc20Abi, functionName: "symbol" },
      { chainId, address, abi: erc20Abi, functionName: "decimals" },
      { chainId, address, abi: erc20Abi, functionName: "balanceOf", args: [holder] },
      { chainId, address, abi: erc20Abi, functionName: "allowance", args: [holder, spender] },
      { chainId, address, abi: oappAbi, functionName: "peers", args: [EID_X] },
      { chainId, address, abi: oappAbi, functionName: "endpoint" },
      { chainId, address: LZ_ENDPOINT_V2, abi: endpointDelegatesAbi, functionName: "delegates", args: [address] },
      { chainId, address: pool, abi: uniswapPoolAbi, functionName: "slot0" },
      { chainId, address: pool, abi: uniswapPoolAbi, functionName: "token0" },
      { chainId, address: USDC, abi: erc20Abi, functionName: "balanceOf", args: [holder] },
      { chainId, address: USDC, abi: erc20Abi, functionName: "allowance", args: [holder, SWAP_ROUTER_02] },
    ],
  });

  const r = reads.data;
  const ok = <T,>(i: number): T | undefined => (r?.[i]?.status === "success" ? (r[i].result as T) : undefined);

  const symbol = ok<string>(0);
  const decimals = ok<number>(1);
  const peerX = ok<`0x${string}`>(4);
  const endpoint = ok<Address>(5);
  const slot0 = ok<readonly [bigint, ...unknown[]]>(7);
  const token0 = ok<Address>(8);
  const poolMatches = Boolean(token && CONTRACTS.demoOftBase && token.toLowerCase() === CONTRACTS.demoOftBase.toLowerCase());
  const price =
    poolMatches && slot0 && token0 && token ? priceFromSqrtPriceX96(slot0[0], token0.toLowerCase() === token.toLowerCase()) : undefined;

  return {
    reads,
    isOft: symbol !== undefined && peerX !== undefined && endpoint !== undefined,
    symbol,
    decimals,
    balance: user ? ok<bigint>(2) : undefined,
    allowance: user && CONTRACTS.alarmExecutor ? ok<bigint>(3) : undefined,
    peerX,
    /** Low 160 bits of the peer: the chain-X token, as `AlarmReactive` derives it. */
    tokenX: peerX ? (`0x${peerX.slice(-40)}` as Address) : undefined,
    endpoint,
    endpointOk: endpoint ? endpoint.toLowerCase() === LZ_ENDPOINT_V2.toLowerCase() : undefined,
    delegate: ok<Address>(6),
    /** Pool price in `ExitMath` units, only for the token whose pool is in `deployments/`. */
    price,
    pool: poolMatches ? CONTRACTS.demoPool : null,
    usdcBalance: user ? ok<bigint>(9) : undefined,
    /** USDC allowance to SwapRouter02, for re-entry. */
    usdcAllowanceRouter: user ? ok<bigint>(10) : undefined,
  };
}
