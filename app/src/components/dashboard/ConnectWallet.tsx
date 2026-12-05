"use client";

import { ArrowSquareOut, CaretRight, Wallet, X } from "@phosphor-icons/react/dist/ssr";
import { useRef } from "react";
import { type Connector, useConnect, useConnection, useConnectors, useDisconnect } from "wagmi";
import { addressUrl, shortHex } from "@/lib/explorer";
import { shortError } from "@/lib/useTx";

/** The two wallets the dashboard offers. `rdns` is the EIP-6963 id the wallet announces itself with. */
const WALLETS = [
  { name: "Rabby", rdns: "io.rabby", install: "https://rabby.io" },
  { name: "MetaMask", rdns: "io.metamask", install: "https://metamask.io/download" },
] as const;

export function ConnectWallet() {
  const { address, chain, isConnected } = useConnection();
  const { disconnect } = useDisconnect();
  const dialog = useRef<HTMLDialogElement>(null);

  if (isConnected && address) {
    const explorer = chain ? addressUrl(chain.id, address) : null;
    return (
      <div className="flex items-center gap-1 whitespace-nowrap text-sm sm:gap-2">
        <span className="flex items-center gap-2 rounded-lg border border-paper/25 py-1.5 pl-3 pr-3 sm:pr-4">
          <Wallet size={18} weight="bold" aria-hidden="true" className={chain ? "text-paper" : "text-alarm"} />
          {/* The network name hides below xl, where the seven tabs need the room; the icon turns orange on a wrong network, and NetworkGuard says so in words. */}
          <span className={chain ? "hidden text-paper/70 xl:inline" : "text-alarm"}>{chain?.name ?? "Wrong network"}</span>
          {explorer ? (
            <a href={explorer} target="_blank" rel="noreferrer" title={address} className="font-mono hover:underline">
              {shortHex(address)}
            </a>
          ) : (
            <span className="font-mono" title={address}>
              {shortHex(address)}
            </span>
          )}
        </span>
        <button type="button" onClick={() => disconnect()} aria-label="Disconnect"
          className="flex items-center rounded-lg p-2 text-paper/70 transition-colors hover:text-paper xl:px-3 xl:py-1.5"
        >
          <X size={18} aria-hidden="true" className="xl:hidden" />
          <span className="hidden xl:inline">Disconnect</span>
        </button>
      </div>
    );
  }

  return (
    <>
      <button
        type="button"
        onClick={() => dialog.current?.showModal()}
        className="flex items-center gap-2 rounded-lg bg-paper py-2 pl-3 pr-4 text-sm font-semibold text-ink transition-colors hover:bg-paper/85"
      >
        <Wallet size={18} weight="bold" aria-hidden="true" />
        Connect wallet
      </button>
      <WalletDialog dialog={dialog} />
    </>
  );
}

/**
 * Wallet picker in a native `<dialog>`: focus moves in and stays in, Esc closes it, and a click on the backdrop
 * closes it too. Each option connects through the wallet's own EIP-6963 announcement, so two installed extensions
 * never fight over `window.ethereum`.
 */
function WalletDialog({ dialog }: { dialog: React.RefObject<HTMLDialogElement | null> }) {
  const connectors = useConnectors();
  const { connect, isPending, variables, error, reset } = useConnect();

  function close() {
    reset();
    dialog.current?.close();
  }

  function pick(connector: Connector) {
    connect({ connector }, { onSuccess: () => dialog.current?.close() });
  }

  return (
    <dialog
      ref={dialog}
      aria-labelledby="wallet-title"
      onClick={(e) => {
        if (e.target === e.currentTarget) close();
      }}
      className="m-auto w-[min(420px,calc(100%-2rem))] rounded-2xl border border-paper/25 bg-ink p-0 text-paper backdrop:bg-ink/70 backdrop:backdrop-blur-sm open:animate-[wallet-in_220ms_cubic-bezier(0.22,1,0.36,1)] motion-reduce:open:animate-none"
    >
      <div className="flex flex-col gap-6 p-6">
        <header className="flex items-start justify-between gap-4">
          <div>
            <h2 id="wallet-title" className="font-display text-2xl">
              Connect a wallet
            </h2>
            <p className="mt-1.5 text-[15px] leading-relaxed text-paper/70">
              Testnet only. nothief never asks for your seed phrase.
            </p>
          </div>
          <button type="button" onClick={close} aria-label="Close" className="-mr-2 -mt-1 rounded-full p-2 text-paper/70 hover:text-paper">
            <X size={20} weight="bold" />
          </button>
        </header>

        <ul className="flex flex-col gap-2">
          {WALLETS.map((wallet) => {
            const connector = connectors.find((c) => c.id === wallet.rdns);
            const connecting = isPending && variables?.connector === connector;
            if (!connector) {
              return (
                <li key={wallet.rdns}>
                  <a
                    href={wallet.install}
                    target="_blank"
                    rel="noreferrer"
                    className="flex items-center gap-4 rounded-xl border border-paper/15 p-4 text-paper/70 transition-colors hover:border-paper/40 hover:text-paper"
                  >
                    <span className="grid size-10 place-items-center rounded-lg bg-paper/10" aria-hidden="true">
                      <Wallet size={22} />
                    </span>
                    <span className="flex flex-1 flex-col">
                      <span className="font-semibold text-paper">{wallet.name}</span>
                      <span className="text-sm">Not detected. Install it</span>
                    </span>
                    <ArrowSquareOut size={18} aria-hidden="true" />
                  </a>
                </li>
              );
            }
            return (
              <li key={wallet.rdns}>
                <button
                  type="button"
                  disabled={isPending}
                  onClick={() => pick(connector)}
                  className="flex w-full items-center gap-4 rounded-xl border border-paper/25 p-4 text-left transition-colors hover:border-alarm disabled:cursor-wait disabled:opacity-60"
                >
                  {connector.icon ? (
                    // The wallet's own icon, a data URI it announced through EIP-6963.
                    // eslint-disable-next-line @next/next/no-img-element
                    <img src={connector.icon} alt="" className="size-10 rounded-lg" />
                  ) : (
                    <span className="grid size-10 place-items-center rounded-lg bg-paper/10" aria-hidden="true">
                      <Wallet size={22} />
                    </span>
                  )}
                  <span className="flex flex-1 flex-col">
                    <span className="font-semibold">{wallet.name}</span>
                    <span className="text-sm text-paper/70">{connecting ? "Confirm in the extension…" : "Detected"}</span>
                  </span>
                  <CaretRight size={18} aria-hidden="true" className="text-paper/60" />
                </button>
              </li>
            );
          })}
        </ul>

        {error ? <p className="text-sm text-alarm">{shortError(error)}</p> : null}
      </div>
    </dialog>
  );
}
