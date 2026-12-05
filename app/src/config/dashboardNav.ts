// The dashboard screens (PRD.md §9), in tab order. Used by the tab bar and by the phone menu.
export const DASHBOARD_NAV = [
  { href: "/dashboard", label: "Overview" },
  { href: "/dashboard/register", label: "Register" },
  { href: "/dashboard/protection", label: "My protection" },
  { href: "/dashboard/activity", label: "Activity" },
  { href: "/dashboard/latency", label: "Latency" },
  { href: "/dashboard/reenter", label: "Re-enter" },
  { href: "/dashboard/drill", label: "Drill" },
] as const;
