import { formatUnits, parseUnits } from "viem";
import { BPS, PRICE_SCALE, USDC_DECIMALS } from "@/config/protocol";

// The `ExitMath` price unit in the browser: stablecoin smallest units per token smallest unit, scaled by 1e36
// (contracts/src/libraries/ExitMath.sol). Same rounding as the contract: always down.

const Q96 = BigInt(2) ** BigInt(96);
const TEN = BigInt(10);

/** Same as `ExitMath.priceFromSqrtPriceX96`, without its bounds check (slot0 of a live pool is in range). */
export function priceFromSqrtPriceX96(sqrtPriceX96: bigint, tokenIsToken0: boolean): bigint {
  if (sqrtPriceX96 === BigInt(0)) return BigInt(0);
  if (tokenIsToken0) return (((sqrtPriceX96 * PRICE_SCALE) / Q96) * sqrtPriceX96) / Q96;
  return (((PRICE_SCALE * Q96) / sqrtPriceX96) * Q96) / sqrtPriceX96;
}

/** USDC per whole token, as a decimal string, for a price in `ExitMath` units. */
export function priceToUsdc(price: bigint, tokenDecimals: number): string {
  return formatUnits(price * TEN ** BigInt(tokenDecimals), 36 + USDC_DECIMALS);
}

/** `ExitMath` price for "USDC per whole token" typed by the user. Throws on input that is not a decimal number. */
export function usdcToPrice(usdcPerToken: string, tokenDecimals: number): bigint {
  return parseUnits(usdcPerToken, 36 + USDC_DECIMALS) / TEN ** BigInt(tokenDecimals);
}

/** Tokens out for `usdcIn` (smallest units) at `price`, minus `slippageBps`. Used for the re-entry minimum output. */
export function minTokensOut(usdcIn: bigint, price: bigint, slippageBps: number): bigint {
  if (price === BigInt(0)) return BigInt(0);
  return (((usdcIn * PRICE_SCALE) / price) * BigInt(BPS - slippageBps)) / BigInt(BPS);
}

/** Trims a decimal string to `digits` significant digits after the leading zeros, for display only. */
export function shortDecimal(value: string, digits = 6): string {
  const [whole, fraction = ""] = value.split(".");
  if (!fraction) return whole;
  if (whole !== "0" && whole !== "-0") return `${whole}.${fraction.slice(0, 2)}`.replace(/\.?0+$/, "");
  const lead = fraction.match(/^0*/)?.[0].length ?? 0;
  return `${whole}.${fraction.slice(0, lead + digits)}`.replace(/\.?0+$/, "");
}

/** Percent typed by the user ("2.5") to basis points (250). `null` when out of range or not a number. */
export function percentToBps(percent: string, min: number, max: number): number | null {
  if (!/^\d+(\.\d{1,2})?$/.test(percent.trim())) return null;
  const bps = Math.round(Number(percent) * 100);
  return bps >= min && bps <= max ? bps : null;
}
