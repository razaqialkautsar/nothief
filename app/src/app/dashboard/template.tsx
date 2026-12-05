import type { ReactNode } from "react";

/** A template remounts on every dashboard navigation, so each screen fades in (globals.css `.page-fade`). */
export default function DashboardTemplate({ children }: { children: ReactNode }) {
  return <div className="page-fade">{children}</div>;
}
