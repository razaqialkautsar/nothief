import type { AppChainId } from "@/config/chains";
import { shortHex, txUrl } from "@/lib/explorer";
import type { TxState } from "@/lib/useTx";
import { SourceLink } from "./SourceLink";

/** One line under a transaction button: what the wallet is doing now, and the tx hash as soon as there is one. */
export function TxStatus({ state, chainId, done }: { state: TxState; chainId: AppChainId; done: string }) {
  if (state.step === "idle") return null;
  const hash = "hash" in state ? state.hash : undefined;
  const link = hash ? (
    <SourceLink href={txUrl(chainId, hash)} mono>
      {shortHex(hash)}
    </SourceLink>
  ) : null;

  const text = {
    switching: "Switch the network in your wallet…",
    signing: "Confirm in your wallet…",
    confirming: "Waiting for the block…",
    done,
    error: state.step === "error" ? state.message : "",
  }[state.step];

  return (
    <p role="status" className={`text-sm ${state.step === "error" ? "text-alarm" : "text-paper/80"}`}>
      {text} {link}
    </p>
  );
}
