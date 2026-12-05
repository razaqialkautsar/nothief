import { createPublicClient, http } from "viem";
import { BASE_SEPOLIA_LOG_RPC, baseSepolia } from "@/config/chains";

/**
 * Event reads on Base Sepolia go through an RPC that accepts wide `getLogs` windows (`config/chains.ts`). Wallet reads
 * and transactions keep using the app's own transport.
 */
export const baseLogs = createPublicClient({ chain: baseSepolia, transport: http(BASE_SEPOLIA_LOG_RPC) });
