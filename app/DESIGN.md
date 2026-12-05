# DESIGN.md: nothief visual system (from the code)

Source: `app/` on branch `feat/landing`, including the uncommitted changes. This file describes what the code does.
If the code changes, update this file in the same PR. The Pencil draft ("nothief Landing", outside the repo) is no
longer the reference.

Rules from the repo that still apply: `CLAUDE.md` §2.2 (every claim is sourced), §2.3 (no mock data, empty states say
"no data yet"), §6.4 (every displayed number links to its tx or read), `PRD.md` §2.3 (judge material only claims
protection for GriffinAI and The Sandbox).

---

## 1. Colour

### 1.1 Tokens (`app/src/app/globals.css`, Tailwind `@theme`)

| Token | Hex | Tailwind class | Role |
|---|---|---|---|
| `--color-ink` | `#000000` | `bg-ink`, `text-ink` | Page background on dark sections, text on light sections |
| `--color-paper` | `#FFFFFF` | `bg-paper`, `text-paper` | Light sections, text on dark sections, 1px lines |
| `--color-alarm` | `#EA7600` | `bg-alarm`, `text-alarm` | Primary action, alarm, progress, active marker, footer |

The page is alternately dark and light (see 4.3). Most text is `paper` on `ink` or `ink` on `paper`.

### 1.2 Tints used in code

| Usage | Class | Where |
|---|---|---|
| Secondary text on light | `text-ink/60` (card numbers), `text-ink/70` (rail labels) | Guarantees, chain rail |
| Secondary text on dark | `text-paper/90` (card lines), `text-paper/60` (card numbers) | Chain cards |
| Chip background | `bg-paper/15` | Chain card chips |
| Divider inside a chain card | `border-paper/25` | Chain cards |
| Shade over the hero sky | `bg-black/20` | Live sky layer |

### 1.3 Colours that are not in the three tokens

These are in the code on purpose. They are exceptions, not mistakes:

| Colour | Where | Why |
|---|---|---|
| `#EA7600` → `#DB6E00` → `#C76400` (orange ramp) | Chain cards, landing and dashboard (`config/chainLook.ts`) | Lighter half of the figure ramp below, light to dark in loop order. White text (paper) on all three: 2.96, 3.38, 4.0:1, below 4.5:1 for body text (see 1.4). Replaced the chain brand blues on 3 Dec |
| White to `#CDCDCD` (no colour) | Chain logo silhouettes, `public/img/chains/` | White base; the logo's own shading kept as pale grey. Made from the logos in `app/asset/` |
| `#355AA2` to `#54 96 CB` (blue gradient) and `#ECF8FF` / `#85BAF6` (cloud) | Hero sky, baked image and live shader | Figma "Clouds" fill, exact values in `HeroArt.tsx` |
| `#FF0000` (`bg-[red]`) | No-entry sign in the hero wordmark | The "o" in "nothief" |
| `#EA760066` to `#EA760000` on `#000` | Radial glow behind the drill call to action | Orange glow, transparent at the edge |
| Grey ramp `#5C5C5C` to `#F1F1F1`, `#A8A8A8`, `#C4C4C4`, `#D3D3D3` | Isometric figures (`public/img/fig-*.svg`) | Figure shading. Figures also use `#000`, `#FFF` and an orange ramp (`#EA7600`, `#DB6E00`, `#C76400`, `#B35A00`, `#9E5000`) |
| 3D Doberman lights: rim `#EA7600`, key `#FFE2C0`, fill `#8A9BB0`, ground `#1A120C` | `DogRunner.tsx` (three.js) | Lighting for the running dog |

The palette is intentionally wider than the three tokens. The three tokens are the core identity (black, white,
orange). Chain brand colours, the hero sky, the sign red and the figure greys are part of the project's own look,
not mistakes. Rule for new colours: use the three tokens first, and write the source next to any new brand or
illustration colour in code.

### 1.4 Contrast (computed with the WCAG formula)

| Pair | Ratio | Result |
|---|---|---|
| `ink` on `alarm` (button labels, Cta) | 7.09:1 | Pass (normal text) |
| `ink/60` on `paper` | 5.74:1 | Pass |
| `ink/70` on `paper` | 8.45:1 | Pass |
| `alarm` on `paper` ("Bridge hijacks", very large) | 2.96:1 | **Fail** for large text (needs 3:1), just below |
| `paper` on chain card `#EA7600` / `#DB6E00` / `#C76400` (15px body) | 2.96 / 3.38 / 4.0:1 | **Fail** for normal text; titles (28px bold) pass 3:1 on the last two only |

Fixes to consider (not applied): raise the chain card text to `paper` at full opacity on Base; use a darker shade of the
Ethereum card or black text on it; make "Bridge hijacks" `ink` and keep the orange as a line or underline. Decide with
Bayu.

---

## 2. Typography

### 2.1 Families

| Role | Family | Loaded how | Code |
|---|---|---|---|
| Everything (body, UI, headings) | **Poppins**, weights 400, 500, 600, 700 | `next/font/google` in `layout.tsx`, variable `--font-poppins` | `--font-sans`, `--font-display` |
| Headings | Poppins 700, `letter-spacing: -0.02em` | `.font-display` in `globals.css` | Class `font-display` |
| Hero tagline "No bot. No server." | **Coolvetica** (declared, not bundled) | Not loaded. Falls back to Poppins | `font-coolvetica` in `HeroArt.tsx` |
| Hero wordmark "nothief" | SVG image (`public/img/hero/nothief.svg`), not text | `next/image` | `HeroArt.tsx` |

Notes:
- Coolvetica is declared in the `@theme` but not in the build. The code comment says it renders only where the font is
  installed. Until it is bundled, the tagline is Poppins.
- The nav logo "nothief" is text in Poppins 700 (`SiteNav.tsx`).
- Anton, Inter and Permanent Marker are not used anywhere in the code.

### 2.2 Sizes used

| Role | Size | Weight | Where |
|---|---|---|---|
| Hero sentence | `clamp(2.75rem, 6.95vw, 6.25rem)`, leading none | 700 | `HeroScroll.tsx` |
| "Automatically." (hero payoff) | `clamp(3.5rem, 12vw, 15rem)` | 700, orange | `HeroScroll.tsx` |
| Section title (Title) | `clamp(3rem, 6.7vw, 6rem)`, leading none | 700 | `page.tsx` |
| Threat headline sub-line | `clamp(1.17rem, 2.62vw, 2.34rem)` | 400 | `page.tsx` |
| Drill title | `clamp(3.5rem, 7.6vw, 6.875rem)`, leading none | 700 | `page.tsx` |
| Pattern heading | `clamp(1.75rem, 2.8vw, 2.5rem)`, leading 1.05 | 700 | `page.tsx` |
| Pattern figure label | `clamp(1.125rem, 1.7vw, 1.625rem)` | 600 | `page.tsx` |
| Step heading | 44px | 700 | `page.tsx` |
| Register step heading | 36px | 700 | `page.tsx` |
| Built with heading | 32px | 700 | `page.tsx` |
| Guarantee heading | 44px (lg: 36px) | 700 | `page.tsx` |
| Footer tagline | 40px, leading 1.1 | 700 | `page.tsx` |
| Footer wordmark | 25vw, leading 0.78, decorative | 700 | `page.tsx` |
| Section lead ("The threat", "Cause on one chain…") | 30px | 500 | `page.tsx` |
| FAQ question | 22px | 600 | `page.tsx` |
| Cta label | 16px | 600 | `Cta.tsx` |
| Body (threat, register) | 17px, leading normal | 400 | `page.tsx` |
| Body (steps, register steps) | 16px, leading 1.55 | 400 | `page.tsx` |
| Body (FAQ answer) | 16px, leading 1.6, max width 760px | 400 | `page.tsx` |
| Body (guarantee, built with, chain card) | 15px | 400 to 500 | `page.tsx`, `ChainRail.tsx` |
| Eyebrow | 15px | 500 | `page.tsx` |
| Small label (chips, card number, rail label) | 12 to 13px | 400 to 600 | `ChainRail.tsx` |
| Nav links | 14px | 500 | `SiteNav.tsx` |

Rules in code:
- Body paragraphs use `text-justify` (justified). Keep it, or change all of them together.
- Text under 14px appears only on chips, card numbers and rail labels.

---

## 3. Layout

### 3.1 Breakpoints and gutters

- Tailwind defaults: `sm` 640px, `md` 768px, `lg` 1024px.
- Gutter: `px-6` (24px) on mobile, `md:px-12` (48px) from 768px.
- Section padding: `py-24` (96px) on mobile, `md:py-[120px]` from 768px. The threat section is the exception: `pt-12` on top.
- Maximum content width: none on most sections. The FAQ answer is capped at 760px. The register text column is 480px at lg.
- Body never scrolls sideways: `body { overflow-x: clip }`.

### 3.2 Hero stage

- The hero art is a fixed 1920 × 1080 stage (`.hero-stage`), scaled to cover `max(100vw, 100svh × 1920/1080)`. It never distorts.
- Positions inside the stage use container units: `u(n) = n / 19.2 cqw`.
- The whole hero is pinned for 6 viewport heights (`PIN_VIEWPORTS`) on wide screens with motion allowed.

### 3.3 Figure sizes (reserved space, px)

| Figure | Size | Where |
|---|---|---|
| Threat pattern | 600 × 400 | `PANEL` |
| Step | 480 × 340 | `STEP_PANEL` |
| Flow | 1344 × 640 | `FLOW_PANEL`, capped to the screen height under the nav |

### 3.4 Section order and background

Page order in `app/src/app/page.tsx`:

| # | Section | Background | Text |
|---|---|---|---|
| 1 | Hero (pinned): sky, doberman, wordmark, sentence | Paper (sky), then ink | Ink on sky; paper on ink |
| 2 | Divider | Paper line | |
| 3 | Threat: two patterns | Paper | Ink |
| 4 | Divider | | |
| 5 | How it works: Watch, Detect, Exit | Ink (default) | Paper |
| 6 | Three chains (flow + chain cards + note) | Paper | Ink |
| 7 | Guarantees (four tiles) | Ink and paper alternating on mobile; paper on lg | Mixed |
| 8 | Register ("Set it once. Sleep.") | Paper | Ink |
| 9 | Built with | Ink | Paper |
| 10 | FAQ ("Fair questions.") | Ink | Paper |
| 11 | Drill call to action | Ink with orange glow | Paper |
| 12 | Footer | Alarm (orange) | Ink |

The page alternates dark and light. Keep that rhythm when adding a section.

### 3.5 Grids

| Block | Mobile | md (768) | lg (1024) |
|---|---|---|---|
| Threat patterns | 1 column, gap 64px | 2 columns, gap 48px | same |
| Steps | 1 column, gap 64px | 3 columns, gap 40px | same |
| Guarantees | 1 column, tile height 240px | 2 columns (sm 640) | 4 columns, gap 40px |
| Register | stacked | stacked | 2 columns, gap 80px (left column 480px) |
| Built with | 1 column | 2 columns (sm 640) | 4 columns |
| FAQ | stacked | stacked | title 420px left, list right |

---

## 4. Components

### 4.1 Nav (`SiteNav.tsx`)

- Fixed pill, 55px high, 16px from the top (`top-4`, compact: `top-3`), `rounded-[30px]`, 0.94px white border, black fill. Width `calc(100% - 2rem)` (desktop: `calc(100% - 113px)`).
- Over the hero it is wide. After the hero it becomes compact (`min(560px, …)`) and moves to `top: 12px`.
- Shows the hero wordmark on the left, all white (`components/Wordmark.tsx`: the hero SVG plus the no-entry ring as
  the "o", in `currentColor`), 18px high.
- Links: 14px, medium. Below `md` they move into the menu (`components/MobileMenu.tsx`): a hamburger after "Launch app" opens a full-screen black sheet with the links at `clamp(2.25rem, 10.5vw, 3.5rem)` and a full-width "Launch app" at the foot. A native `<dialog>`; gsap wipes the sheet down and staggers the links in; Escape and the close button run the wipe back. No motion with reduced motion. On compact, only "How it works", "Drill" and "GitHub" remain.
- Active section: a 6px orange dot to the left of the link (`aria-current="location"`).
- Page progress: a 2px orange bar along the bottom, inset 24px from each side.
- "Launch app" is the Cta in the alarm tone, pill shape.

### 4.2 Cta (`Cta.tsx`)

- Shape: `rounded-lg`, padding 16px × 24px, text 16px, weight 600.
- Tones:
  - `alarm`: orange fill, black text. The main action.
  - `paper`: white fill, black text. The second action.
  - `ink`: black fill, white text (defined, currently not used).
- Hover: opacity 85%.
- No target yet (`href` null): same look, `aria-disabled`, `title="Not live yet"`, `cursor-not-allowed`. Not a link.
- Targets that are null right now: launch app, register, drill, buildathon, DoraHacks (`lib/links.ts`).

### 4.3 Divider and Title

- Divider: 1px white line full width, with an 8px white square at the centre (raised 4px).
- Title: `font-display`, clamp(3rem, 6.7vw, 6rem), leading none.
- Eyebrow: 15px, medium.

### 4.4 Threat patterns

- Two articles on a grid. Each: number + suffix ("1st", "2nd") + name in the pattern heading, then the figure with
  the one-line head set in its top band, then the description (17px, justified).
- Figures appear one after the other as the section is held (`PinnedStage` and `RevealInStage`).

### 4.5 How it works (steps)

- Three list items: heading "01 Watch", an icon (lucide, 28px), the figure (480 × 340), then the description.
- Icons animate in CSS (see 6.3).

### 4.6 Chain cards (`ChainRail.tsx`)

- Three cards in a row (column on mobile), `rounded-3xl`, padding 28px, background from the orange ramp (`config/chainLook.ts`),
  white text, and the chain's white logo silhouette (56px) in the top-right corner.
- Inside: number (13px, paper/60), name (Poppins 700, 28px), chips "chain ID …" and the note (`paper/15`, rounded-full, 12px),
  a divider (`paper/25`), the component tag (paper fill, ink text, rounded-full, 13px, semibold), then two lines (15px, paper/90).
- Between cards, a link: a label ("event", "callback") above a 2px dashed rail with a moving signal dot. The callback link is orange; the event link is `ink/70`.
- Animation: cards rise 24px and fade in, staggered by 0.12s (GSAP, motion allowed only).

### 4.7 Guarantees

- Four tiles. On mobile: 240px tall, alternating black and white, bordered top and bottom, text left/justified.
- On lg: a ruled grid with a number (13px, ink/60), the heading (36px), and the line (15px, medium).

### 4.8 Register

- Left column: eyebrow "For holders", title "Set it once. Sleep.", the paragraph, and the orange Cta "Protect my tokens".
- Right column: four rows, each with a top border (1px ink), number (Poppins 700, 28px), heading (36px), description (16px).

### 4.9 Built with

- Eyebrow, then four items in a grid. Each has a top border (1px white), heading (32px), and a 15px description.
- Text only. No logos.

### 4.10 FAQ

- Native `<details open>`. Each question is a `<summary>` at 22px, semibold, with a Plus or Minus icon on the right.
- All answers are open by default. Dividers are 1px white top borders.

### 4.11 Drill call to action

- Full-width block, min height 640px, centred column.
- Background: `radial-gradient(140% 120% at 50% 100%, #EA760066, #EA760000), #000`.
- Eyebrow, title with a line break ("Play the thief. / Watch the exit."), paragraph (17px, max 560px), and two Ctas
  (orange "Run the drill", white "Read the docs").

### 4.12 Footer

- Full orange block. Text black.
- Left: tagline 40px ("Your tokens leave before the thief does.").
- Right: three link columns (heading 14px medium, links 16px semibold). A link with no target is plain text with a "Not live yet" tooltip (`title`), not a link (see 4.2).
- Bottom: the wordmark "nothief" at 25vw, decorative (`aria-hidden`), overflow hidden.

### 4.13 Hero (`HeroScroll.tsx`, `HeroArt.tsx`)

- Layers, back to front: baked sky (`sky.webp`), optional live sky shader (WebGPU only), birds, chrome card
  (`card.webp`, with white frame), Doberman in motion streaks (`dog-stretch.webp`), birds mirrored, a right cloud, the
  Doberman face (`dog-face.webp`, alt "A Doberman in orange-tinted aviator sunglasses, on guard"), a bottom-left cloud,
  the wordmark SVG with the red no-entry sign, and a top-left cloud in front of everything.
- Text: the tagline "No bot. No server." (Coolvetica, not loaded), the sentence "When a bridge gets hijacked, your tokens exit to USDC." (Poppins 700, paper), and the payoff "Automatically." (orange).
- The sentence scrolls across the screen in one line. Then the payoff lands, and a 3D Doberman runs in and leaps into the lens.
- Reduced motion or no JS: the hero and the headline are two plain sections, and nothing moves.

### 4.14 Figures (`LiveFigure.tsx`)

- Renders as a still `<img>` first. When near the viewport and motion is allowed, it fetches the SVG and swaps it in.
- Reserves its size before loading.
- Figures with `data-layer` stack from the bench upward while a PinnedStage holds the page.

---

## 5. Motion

### 5.1 Libraries

- GSAP 3.15 with ScrollTrigger and `@gsap/react` (`useGSAP`).
- three 0.170 for the 3D runner (`DogRunner.tsx`, model `/models/doberman-run.glb`).
- `@figma/expressive-components` 0.2 for the sky shader (`ShaderFill`, WebGPU only).
- lucide-react 1.80 for icons.

### 5.2 Scroll patterns

- **PinnedStage**: holds content in place for N viewports (threat 1.3, steps 1.5, flow 1.2). Wide screens only.
- **RevealInStage**: fades a block in at a given point within the hold (`REVEAL_SPAN` 0.05).
- **Hero**: pinned for 6 viewports, scrubbed (scrub 1). Zoom into the nose at 3×, then 12× into black, then the sentence, then the Doberman jump.

### 5.3 Small loops (CSS, `globals.css`)

| Element | Motion | Duration |
|---|---|---|
| Rail | Dashed line flows; signal dot runs along it | 0.8s dash, 2.4s dot |
| Step icon "Watch" | Eye blinks, pupil looks left and right | 4s |
| Step icon "Detect" | Siren light: white → orange → white | 2.4s |
| Step icon "Exit" | Arrows swap left and right | 2.4s alternate |

### 5.4 Reduced motion

- Every motion check uses `prefers-reduced-motion`:
  - Pinning and scrubbing are off (GSAP `matchMedia`).
  - Rail animation and dot are off (`motion-reduce` and the CSS media query).
  - Step icon loops are off (`motion-no-preference` only).
  - Figures stay as still images.
  - The sky shader shows the still version and does not drift.
  - The nav transition is off.
- Keep this rule for any new motion.

---

## 6. Imagery and assets

| File | Use |
|---|---|
| `public/img/hero/sky.webp` | Baked sky: cloud fill, dither, 20% shade, white frame |
| `public/img/hero/card.webp` | Chrome card with drop shadow |
| `public/img/hero/dog-face.webp` | The Doberman face (the one in use). Background handled in the export |
| `public/img/hero/dog-stretch.webp` | Motion-streaked Doberman |
| `public/img/hero/birds.webp`, `cloud-top.webp`, `cloud-right.webp`, `cloud-bottom.webp` | Hero decoration |
| `public/img/hero/nothief.svg` | Wordmark |
| `public/img/hero/no-entry-ring.svg` | Ring of the no-entry sign |
| `public/img/fig-peer.svg`, `fig-delegate.svg` | Threat figures (patch panel, approval stamp) |
| `public/img/fig-watch.svg`, `fig-detect.svg`, `fig-exit.svg` | Step figures (ticker reader, pin-tumbler comparator, coin changer) |
| `public/img/fig-flow.svg` | Flow figure (three benches, relay, valve, canister) |
| `public/models/doberman-run.glb` | 3D Doberman for the hero runner |

Rules from the code:
- Export at the frame edge so each layer sits where its visible part starts.
- Do not resize baked images with `next/image`. Resampling smears the dither. The code uses `unoptimized`.
- Every image has alt text. Decorative images use `alt=""`.
- Figure alt text describes the picture as a physical object (a patch panel, a stamp), not the protocol, to keep the metaphor.

---

## 7. Accessibility (what the code does)

- One `h1` with `sr-only` "nothief", and a `section` labelled "nothief".
- Nav: `aria-label="Main"`, active link with `aria-current="location"`.
- Disabled links are `aria-disabled` with a title.
- FAQ uses native `<details>`, so it works without JS.
- External links open in a new tab with `rel="noreferrer"`.
- Reduced motion is respected everywhere (5.4).
- The footer wordmark is `aria-hidden`.
- Contrast: see 1.4. Four pairs fail today.

---

## 8. Claims and copy

- Protection is claimed for two patterns only: GriffinAI (peer change) and The Sandbox (delegate change). `PRD.md` §2.3.
- Chain X is Ethereum Sepolia. Unichain Sepolia is not used. (Team decision 25 Nov.)
- No latency numbers are shown until gate G5 produces our own measurement.
- Every drill is labelled as a drill played by the team.
- Copy is English (`CLAUDE.md` §6.1).
- Links that do not exist yet show "Not live yet", not a page that looks real.

---

## 9. Open items

1. **Colour skill.** The local skill `.claude/skills/color-60-30-10/SKILL.md` still says three colours only. The
   project's palette is intentionally wider (see 1.3), so the skill should be updated to match this file.
2. **Contrast fails** (1.4). Four pairs. Decide the fix with Bayu.
3. **Coolvetica** is declared but not bundled. Bundle it, or remove the reference.
4. **Justified text** is used on every body paragraph. Check on narrow screens.
5. **Hero source.** The code follows a Figma frame. The Pencil draft is a different layout. Only one should be the reference.
6. **Name capitalisation**: "nothief" lowercase in code (nav, footer, metadata title). Keep unless Raka decides otherwise.

---

## 10. Dashboard (`app/src/app/dashboard`)

Operate surface: same tokens and type as the landing page, quieter. Ink ground, paper text, 1px `paper/15` lines.
The chrome stays black and white; orange is kept for the alarm lamp, real alarm states and the chain cards.

Direction (unslop pass, 3 Dec 2026):

- **Character:** watchful, exact, unhurried.
- **World:** a night guard's control room: black, white light, one orange alarm lamp.
- **Moments:** the last-alarm trace on Overview and the latency figure.
- **Signature:** the lamp (`Lamp` in `components/dashboard/ui.tsx`): a small orange dot on what is live or alarmed, a
  hollow ring otherwise. Used only there, never as decoration.

- **Shell:** one bar: the white wordmark (18px high, `components/Wordmark.tsx`), the screen tabs in the landing nav's
  pill shape (`rounded-[30px]`, active tab paper fill / ink text, centred), the wallet on the right. The white pill
  slides to the new tab with gsap (0.55 s). Below 1100px the tabs are replaced by a hamburger next to the wallet that
  opens the same full-screen menu as the landing. Each screen fades in on navigation (`template.tsx`, 0.4 s, opacity only). No network chip. Seven tabs: Overview, Register, My protection, Activity, Latency, Re-enter, Drill.
- **Headings:** Poppins 600 on the dashboard (`.dash .font-display`), no trailing period. Page title
  `clamp(2.25rem, 4.4vw, 3.5rem)`, one short phrase ("The loop on testnet").
- **Panels:** `rounded-2xl`, 1px `paper/15` border, no shadow. Headings 24px. Register uses plain titles (Token,
  Settings, Sign) with a muted mono step number, because the order is the task.
- **Radius by size:** chips and badges `rounded-md`, small buttons `rounded-lg`, buttons and tiles `rounded-[10px]`,
  panels and cards `rounded-2xl`.
- **Overview:** title and notice, then the last-alarm trace (seconds from the hijack block to the exit callback, both
  Base Sepolia timestamps, plus the three stops with UTC time and tx links), then chain cards, then Health. Gate
  experiments sit in a closed `<details>` under the two protection contracts.
- **Chain cards:** same look as the landing cards (`config/chainLook.ts`): orange ramp fill in loop order, white logo
  silhouette top right (48px), live block heights. The rails between them are static here; only live data moves.
- **Health cards:** one chain each, so they take that chain's card look (`chainLookFor` in `config/chainLook.ts`):
  orange fill, white text, logo silhouette top right (40px), chain name above the contract name. Secondary text is
  `paper/85` on orange. The debt alert and "Read failed" sit inside as an ink block, so they still stand out.
- **Wallet:** Phosphor `Wallet` icon on an off-white "Connect wallet" button (`rounded-lg`, paper fill, ink text). It
  opens a native `<dialog>` with Rabby and MetaMask (their EIP-6963 icons when detected, an install link when not).
- **Notices:** anything to read before going on is an orange card with white text (`bg-alarm text-paper`): limits
  (executor not deployed, blockers), and alarms (debt, 1-of-1 DVN, changed baseline), which are also semibold and
  `role="alert"`. A plain "all good" note is a hairline box with a hollow lamp. Dashed outline = "No data yet." empty
  state. White on `#EA7600` is about 3.0:1, below AA for body text: a team choice, see §1.4.
- **Phones and laptops (below `xl`, checked at 370 to 390px and 1164px):** wordmark and wallet share the first row;
  the wallet chip drops the network name and Disconnect becomes an `X` icon. The seven screens live in the menu (current one marked with the orange lamp). Fact lists stack the label above the value. Full addresses wrap (`break-all`). No screen scrolls sideways.
- **Activity:** one timeline for both chains, newest first: `AlarmReactive` on Lasna and `AlarmExecutor` on Base
  Sepolia. Lamp colours: orange for an alarm or a failed sell, white for a callback or a sell, hollow for the rest.
- **"Expansion?":** an orange badge on a My protection card when `AlarmReactive` armed S2 for an EID that is not the
  token's own pair, with a notice that links the Lasna tx and Re-enter.
- **Drill:** a readiness list read from the chain, no buttons that send anything. Nine checks (executor linked,
  executor and AlarmReactive funded and out of debt, a holder registered, token tracked, baselines recorded, peer and
  delegate still equal to the baseline). Orange lamp = not ready yet, hollow = ready. Once a peer or delegate differs
  from its baseline the headline reads "A hijack is in effect". The hijack itself is a drill transaction played by the
  team from the token owner's wallet (CLAUDE.md §3: no attack button, no owner key in the app). The self-serve judge
  drill (M13) needs `DrillFactory`, which is not in the repo yet.
- **Browser surfaces (`.dash`):** orange text selection, 2px orange focus ring, tabular numerals in tables and lists.
- **Data rule:** every value is an on-chain read or a tx and links to the explorer (`SourceLink`).

## Landing on phones

- Below `md` the hero uses its own portrait stage (1080 x 1920, `.hero-stage` in globals.css): the wordmark card on top
  with the tagline centred under it, the Doberman face in the middle, clouds at the edges. From `md` it is the 1920 x 1080
  Figma frame. One DOM serves both: each layer sets its wide and phone box as custom properties (`layer()` in
  `HeroArt.tsx`) and `.hl` picks the pair. The stretched Doberman and the mirrored birds are wide-only.
- The scroll story is the same on both; the wordmark leaves upwards on phones and sideways on wide screens, and the zoom
  targets the nose on each stage (`HeroScroll.tsx`). "Automatically." is smaller below `md`.
