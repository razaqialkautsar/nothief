"use client";

import { usePathname } from "next/navigation";
import { DASHBOARD_NAV } from "@/config/dashboardNav";
import { MobileMenu } from "../MobileMenu";

/** The dashboard's phone menu: the same seven screens as the tab bar, with the open one marked. */
export function DashboardMenu() {
  const pathname = usePathname();
  return (
    <MobileMenu
      items={DASHBOARD_NAV}
      isCurrent={(item) => item.href === pathname}
      home="/"
      buttonClassName="min-[1100px]:hidden"
    />
  );
}
