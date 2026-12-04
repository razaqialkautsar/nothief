import type { Address } from "viem";
import { baseSepolia, ethereumSepolia, lasna, LZ_EID } from "./chains";
import { deployedAddress } from "./deployments";

// Third-party contracts the dashboard calls on Base Sepolia. Same constants as `contracts/script/DeployAlarmExecutor.s.sol`.

/** Uniswap SwapRouter02 on Base Sepolia. [Fact: Uniswap docs, code and `WETH9()` checked on-chain 25 Nov 2026] */
export const SWAP_ROUTER_02: Address = "0x94cC0AaC535CCDB3C01d6787D6413C739ae12bc4";

/** USDC on Base Sepolia. [Fact: Circle docs; `symbol()` = USDC, 6 decimals, checked on-chain 25 Nov 2026] */
export const USDC: Address = "0x036CbD53842c5426634e7929541eC2318f3dCF7e";
export const USDC_DECIMALS = 6;

/** Fee tier of the DemoOFT/USDC pool from gate G6 (`deployments/base-sepolia.json`), and of every executor swap. */
export const POOL_FEE = 3000;

/** Chain X is Ethereum Sepolia (team decision, 25 Nov 2026). */
export const EID_BASE = LZ_EID[baseSepolia.id];
export const EID_X = LZ_EID[ethereumSepolia.id];

/** `ExitMath` price unit: stablecoin smallest units per token smallest unit, scaled by 1e36. */
export const PRICE_SCALE = BigInt(10) ** BigInt(36);

/** Basis points, as in `AlarmExecutor.BPS`. */
export const BPS = 10_000;

/** `AlarmExecutor.FailureMode`, in enum order. */
export const FAILURE_MODES = [
  {
    value: 0,
    label: "Stop",
    detail: "One attempt only. If the first sell fails, your tokens stay where they are.",
  },
  {
    value: 1,
    label: "Ladder",
    detail: "Full amount, then half, then the rest at up to 50% slippage. The contract default.",
  },
  {
    value: 2,
    label: "Any price",
    detail: "One attempt with no minimum output. Fastest exit, worst price protection.",
  },
] as const;

/** Addresses from `deployments/<chain>.json`. `null` until the contract is deployed. */
export const CONTRACTS = {
  alarmExecutor: deployedAddress(baseSepolia.id, "AlarmExecutor"),
  alarmReactive: deployedAddress(lasna.id, "AlarmReactive"),
  alarmProbe: deployedAddress(baseSepolia.id, "AlarmProbe"),
  baselineReporter: deployedAddress(ethereumSepolia.id, "BaselineReporter"),
  demoOftBase: deployedAddress(baseSepolia.id, "DemoOFT"),
  demoPool: deployedAddress(baseSepolia.id, "UniswapV3Pool_DemoOFT_USDC_3000"),
} as const;

/**
 * Lasna block of the end-to-end `AlarmReactive` deploy tx `0x8ab28e31…e016` (receipt read on Lasna, 4 Dec 2026). Event
 * reads start here.
 */
export const ALARM_REACTIVE_FROM_BLOCK = BigInt(9_852_502);

/** Base Sepolia block of the `AlarmExecutor` deploy tx `0x25d38d8f…bf34` (receipt read on Base Sepolia, 4 Dec 2026). */
export const ALARM_EXECUTOR_FROM_BLOCK = BigInt(66_887_223);
/** Widest `getLogs` window `BASE_SEPOLIA_LOG_RPC` accepts. */
export const BASE_LOG_RANGE = BigInt(50_000);

/** Lasna RPC answers `getLogs` for at most 30,000 blocks (error -32012, checked 3 Dec 2026). */
export const LASNA_LOG_RANGE = BigInt(30_000);
