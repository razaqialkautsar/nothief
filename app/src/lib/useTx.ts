"use client";

import { useState } from "react";
import type { Abi, ContractFunctionArgs, ContractFunctionName, Hash, TransactionReceipt } from "viem";
import { useConfig } from "wagmi";
import { getConnection, switchChain, waitForTransactionReceipt, writeContract } from "wagmi/actions";
import type { AppChainId } from "@/config/chains";

export type TxState =
  | { step: "idle" }
  | { step: "switching" | "signing" }
  | { step: "confirming"; hash: Hash }
  | { step: "done"; hash: Hash; receipt: TransactionReceipt }
  | { step: "error"; message: string; hash?: Hash };

type WriteRequest<abi extends Abi, name extends ContractFunctionName<abi, "nonpayable" | "payable">> = {
  address: `0x${string}`;
  abi: abi;
  functionName: name;
  args: ContractFunctionArgs<abi, "nonpayable" | "payable", name>;
  value?: bigint;
};

/** First line of a wallet or RPC error, without viem's long "Request Arguments" block. */
export function shortError(error: unknown): string {
  const e = error as { shortMessage?: string; message?: string };
  return (e.shortMessage ?? e.message ?? "Unknown error").split("\n")[0];
}

/**
 * Sends one contract write from the user's wallet on `chainId`: switches the wallet to that chain first, then waits
 * for the receipt. A reverted tx ends in `error` with its hash, so the user can open it on the explorer.
 */
export function useTx() {
  const config = useConfig();
  const [state, setState] = useState<TxState>({ step: "idle" });

  async function send<abi extends Abi, name extends ContractFunctionName<abi, "nonpayable" | "payable">>(
    chainId: AppChainId,
    request: WriteRequest<abi, name>,
  ): Promise<TransactionReceipt | null> {
    let hash: Hash | undefined;
    try {
      if (getConnection(config).chainId !== chainId) {
        setState({ step: "switching" });
        await switchChain(config, { chainId });
      }
      setState({ step: "signing" });
      // The generic request is checked by the caller's types; wagmi's overloads cannot follow it here.
      hash = await writeContract(config, { ...(request as object), chainId } as never);
      setState({ step: "confirming", hash });
      const receipt = await waitForTransactionReceipt(config, { hash, chainId });
      if (receipt.status !== "success") {
        setState({ step: "error", message: "The transaction reverted.", hash });
        return null;
      }
      setState({ step: "done", hash, receipt });
      return receipt;
    } catch (error) {
      setState({ step: "error", message: shortError(error), hash });
      return null;
    }
  }

  const busy = state.step === "switching" || state.step === "signing" || state.step === "confirming";
  return { state, send, busy, reset: () => setState({ step: "idle" }) };
}
