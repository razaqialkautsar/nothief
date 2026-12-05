"use client";

import { List, X } from "@phosphor-icons/react/dist/ssr";
import gsap from "gsap";
import Link from "next/link";
import { usePathname } from "next/navigation";
import { type ReactNode, useCallback, useEffect, useId, useRef, useState } from "react";
import { Wordmark } from "./Wordmark";

export type MenuItem = { label: string; href: string };

type Props = {
  items: readonly MenuItem[];
  /** The item whose page is open, marked with the alarm lamp. Dashboard only; the landing has no current page. */
  isCurrent?: (item: MenuItem) => boolean;
  /** One action at the foot of the menu (the landing's "Launch app"). */
  action?: ReactNode;
  /** Where the wordmark in the menu links to. */
  home: string;
  /** Classes for the button that opens the menu, so each bar can size and place it. */
  buttonClassName?: string;
};

const OPEN = { duration: 0.7, ease: "power3.inOut" } as const;
const CLOSE = { duration: 0.5, ease: "power3.inOut" } as const;

/**
 * The phone menu: a hamburger that opens a full-screen sheet with large links. A native `<dialog>` gives the focus
 * trap, the inert page behind it and Escape; gsap does the motion: the sheet wipes down from the top and the links
 * rise in one after the other. With reduced motion it opens and closes at once.
 */
export function MobileMenu({ items, isCurrent, action, home, buttonClassName = "" }: Props) {
  const id = useId();
  const dialog = useRef<HTMLDialogElement>(null);
  const [open, setOpen] = useState(false);
  const pathname = usePathname();

  const reduced = () => window.matchMedia("(prefers-reduced-motion: reduce)").matches;

  const show = useCallback(() => {
    const el = dialog.current;
    if (!el || el.open) return;
    el.showModal();
    // Focus the sheet itself, so no link shows a focus ring just because the sheet opened.
    el.focus({ preventScroll: true });
    setOpen(true);
    document.documentElement.style.overflow = "hidden";
    if (reduced()) return;
    const parts = el.querySelectorAll("[data-menu-part]");
    gsap.killTweensOf([el, parts]);
    gsap.fromTo(el, { clipPath: "inset(0% 0% 100% 0%)" }, { clipPath: "inset(0% 0% 0% 0%)", ...OPEN });
    gsap.fromTo(
      parts,
      { y: 48, autoAlpha: 0 },
      { y: 0, autoAlpha: 1, duration: 0.8, ease: "power3.out", stagger: 0.07, delay: 0.25 },
    );
  }, []);

  const hide = useCallback(() => {
    const el = dialog.current;
    if (!el || !el.open) return;
    const finish = () => {
      el.close();
      gsap.set(el, { clearProps: "clipPath" });
      document.documentElement.style.overflow = "";
      setOpen(false);
    };
    if (reduced()) return finish();
    const parts = el.querySelectorAll("[data-menu-part]");
    gsap.killTweensOf([el, parts]);
    gsap.to(parts, { y: -24, autoAlpha: 0, duration: 0.25, ease: "power2.in", stagger: 0.03 });
    gsap.to(el, { clipPath: "inset(0% 0% 100% 0%)", ...CLOSE, delay: 0.1, onComplete: finish });
  }, []);

  // Escape runs the same wipe as the close button instead of cutting the sheet.
  useEffect(() => {
    const el = dialog.current;
    if (!el) return;
    const onCancel = (e: Event) => {
      e.preventDefault();
      hide();
    };
    el.addEventListener("cancel", onCancel);
    return () => el.removeEventListener("cancel", onCancel);
  }, [hide]);

  // A page change (a dashboard tab was chosen) closes the sheet at once, under the new page's fade.
  useEffect(() => {
    const el = dialog.current;
    if (el?.open) {
      gsap.killTweensOf(el);
      el.close();
      gsap.set(el, { clearProps: "clipPath" });
      document.documentElement.style.overflow = "";
      setOpen(false);
    }
  }, [pathname]);

  // The sheet is a phone layout. If the window grows past it while open, put it away.
  useEffect(() => {
    const mq = window.matchMedia("(min-width: 1100px)");
    const onChange = () => {
      const el = dialog.current;
      if (mq.matches && el?.open) {
        el.close();
        document.documentElement.style.overflow = "";
        setOpen(false);
      }
    };
    mq.addEventListener("change", onChange);
    return () => mq.removeEventListener("change", onChange);
  }, []);

  return (
    <>
      <button
        type="button"
        onClick={show}
        aria-label="Open menu"
        aria-expanded={open}
        aria-controls={id}
        className={`flex size-10 flex-none items-center justify-center rounded-lg text-paper transition-colors hover:bg-paper/10 ${buttonClassName}`}
      >
        <List size={24} weight="bold" aria-hidden="true" />
      </button>

      <dialog
        ref={dialog}
        id={id}
        aria-label="Menu"
        tabIndex={-1}
        className="fixed inset-0 outline-none m-0 h-dvh max-h-none w-screen max-w-none overflow-y-auto bg-ink p-0 text-paper backdrop:bg-transparent"
      >
        <div className="flex min-h-dvh flex-col px-6 pb-8 pt-4">
          <div className="flex items-center justify-between">
            <a href={home} aria-label="nothief home" className="text-paper" onClick={hide}>
              <Wordmark className="block h-[18px] w-auto" />
            </a>
            <button
              type="button"
              onClick={hide}
              aria-label="Close menu"
              className="flex size-10 items-center justify-center rounded-lg text-paper transition-colors hover:bg-paper/10"
            >
              <X size={24} weight="bold" aria-hidden="true" />
            </button>
          </div>

          <nav aria-label="Menu" className="flex flex-1 flex-col justify-center py-10">
            <ul className="flex flex-col">
              {items.map((item) => {
                const current = isCurrent?.(item) ?? false;
                const external = item.href.startsWith("http");
                const Anchor = item.href.startsWith("/") ? Link : "a";
                return (
                  <li key={item.href} data-menu-part className="border-t border-paper/15 first:border-t-0">
                    <Anchor
                      href={item.href}
                      aria-current={current ? "page" : undefined}
                      onClick={hide}
                      {...(external ? { target: "_blank", rel: "noreferrer" } : {})}
                      className="flex items-center gap-4 py-4 font-display text-[clamp(2.25rem,10.5vw,3.5rem)] leading-none text-paper/90 transition-colors hover:text-paper aria-[current=page]:text-paper"
                    >
                      <span
                        aria-hidden="true"
                        className={`size-2.5 flex-none rounded-full ${current ? "bg-alarm" : "border border-paper/40"}`}
                      />
                      {item.label}
                    </Anchor>
                  </li>
                );
              })}
            </ul>
          </nav>

          {action ? (
            <div data-menu-part className="flex flex-col">
              {action}
            </div>
          ) : null}
        </div>
      </dialog>
    </>
  );
}
