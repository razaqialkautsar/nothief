// Every outbound link on the landing page. `null` means the target does not exist yet; the UI shows it as
// unavailable instead of linking to a page that looks real but is not.
const REPO = "https://github.com/razaqialkautsar/nothief";

export const LINKS = {
  github: REPO,
  docs: `${REPO}/tree/main/docs`,
  contracts: `${REPO}/tree/main/deployments`,
  launchApp: "/dashboard",
  register: "/dashboard/register",
  drill: "/dashboard/drill", // read-only readiness screen; the drill itself is played by the team (docs/drill-guide.md)
  evidence: `${REPO}/blob/main/docs/gates.md`, // tx hashes of the full-loop runs
  buildathon: null, // add the verified event URL
  doraHacks: null, // add once the BUIDL page exists
} as const satisfies Record<string, string | null>;

export const NAV = [
  { label: "How it works", href: "#how-it-works" },
  { label: "Drill", href: "#drill" },
  { label: "Docs", href: LINKS.docs },
  { label: "GitHub", href: LINKS.github },
] as const;
