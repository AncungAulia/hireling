# CLAUDE.md: apps/fe/

The web app: the landing page plus a small UI for paid actions (Register, Vouch, CreateJob, OpenDispute) if gnoweb TxLinks cannot attach `-send` (PRD OQ-9). Owner: Dilly. Root rules in `/CLAUDE.md` also apply.

**Update this file in the same PR whenever you change commands, env vars, routes or the data layer.**

## Before writing code

1. Use the repo skill `frontend-starter-kit` (in `.claude/skills/`) for every change here.
2. **Design first.** A screen is built only after its design is merged in `/design/hireling.pen`. Link the design frame in the PR.
3. Whether the paid-action UI is needed depends on OQ-9 (checked in week 0). Until then, build the landing page only.

## Overrides to `frontend-starter-kit`

This project wins over the skill wherever they disagree:

- **Package manager: bun.**
- **No REST backend.** The skill's data layer (axios → api function → hook) becomes: `lib/gnoClient.ts` (one Gno RPC client, the equivalent of `apiClient.ts`) → module api functions calling read functions through `vm/qeval` (`ProfileJSON`, `JobJSON`, `TrustScore`, …) → TanStack Query hooks. Writes go through the **Adena** wallet. There is no axios and no mock mode.
- **UI language: English. Locale `en-US`, time zone `UTC`.** Amounts are shown in GNOT (1 GNOT = 1,000,000 ugnot) through `lib/format.ts`.
- The interface it reads is `/docs/interface.md`. A missing read function means an `interface-change` issue, not a workaround.

## Env vars (`apps/fe/.env.local`, never committed; names in `.env.example`)

`NEXT_PUBLIC_GNO_RPC_URL`, `NEXT_PUBLIC_GNO_CHAIN_ID`, `NEXT_PUBLIC_HIRELING_REALM` (realm path of the deployed version, e.g. `gno.land/r/<ns>/hireling/v1`), `NEXT_PUBLIC_GNOWEB_URL`. Optional: `NEXT_PUBLIC_DEMO_AGENT`, the g1 address the lookup's "Try a demo agent" button checks (#99; the Auditor on Onyx). The landing's Collateral section reads the same address (#124). Empty hides the button and makes Collateral show its error state; a malformed value stops the build. Read only through `src/lib/env.ts`, which fails on a missing value. The `v1` realm is deployed on Onyx (11 Dec, see `sc/CLAUDE.md`).

## Commands

Run from `apps/fe/` in WSL (bun only):

```bash
bun install
bun run dev          # next dev
bun run typecheck    # tsc --noEmit
bun run lint         # eslint
bun run test         # Vitest (not bun's own runner: bun test would skip the Vitest setup)
bun run build        # static export to out/ (output: "export")
bun run format       # prettier --write
```

A commit passes `bun run typecheck && bun run lint && bun run test && bun run build`.

## Where things are

- UI profile (language, theme, number and date format, glossary): `docs/ui-profile.md` in this folder, not in `/docs/` (that is Ancung's folder).
- Design tokens: `src/app/tokens.css` is a byte-for-byte copy of `design/tokens.css` (pinned by `src/app/tokens.test.ts`). Change the variable in `design/hireling.pen` first, then the CSS, then copy. The shadcn variable names are mapped onto these tokens in `src/app/globals.css`.
- Dark is the default theme; light applies under `[data-theme="light"]` (`next-themes`, attribute `data-theme`).
- **Live figures on the landing (#124):** Why money reads `SolvencyJSON().held` and `TreasuryBalance()` (`src/modules/realm`), Collateral reads `ProfileJSON(NEXT_PUBLIC_DEMO_AGENT)`. Each shows skeletons while it reads and a "could not be read" card with Try again on failure (`ChainError` in `landing/components/layout.tsx`). Never a sample number. Trust travels still shows labelled Example figures until its design lands.
- The site is a static export (`output: "export"`): no server code, no route handlers.
- Routes: `/` (the landing) and the 404 page (`src/app/not-found.tsx` → `out/404.html`, design: the `404 ·` frames). Tab titles use the template `<page> | Hireling`.

## Motion (landing)

GSAP 3 (ScrollTrigger, CustomEase) and Lenis, in `src/modules/landing/motion/LandingMotion.tsx`. Sections opt in with data attributes (`data-words`, `data-reveal`, `data-clip`, `data-grow`, `data-draw`, `data-parallax`, `data-hero*`); the component explains each one. Pure maths (eases, reveal point, draw direction) lives in `src/lib/motion.ts` with tests.

- Only `transform`, `opacity` and `clip-path` animate, except the trust card's score ring, which writes `stroke-dasharray` (#141).
- No `backdrop-filter` on section-sized layers (the flutes): it is re-run over the screen on every scroll frame (#119). Glass blur stays on small elements (cards, chips, the header pill).
- Lenis runs first in the GSAP ticker (`gsap.ticker.add(tick, false, true)`), so it scrolls before GSAP writes the frame's transforms; the other order forces a style recalculation every frame (#119).
- Eases: `--ease-out` `cubic-bezier(0.23, 1, 0.32, 1)` for entering, `--ease-in-out` `cubic-bezier(0.77, 0, 0.175, 1)` for moving across. Never `ease-in`.
- Everything runs inside `gsap.matchMedia()` with `prefers-reduced-motion: no-preference`; with reduced motion, content shows and Lenis is off.
- A block already past its trigger on load shows at once.
- Hover effects (`.lift`) only for `(hover: hover) and (pointer: fine)`.
- Headings render through `MaskWords`, which keeps an `sr-only` copy of the full sentence.
- Important numbers do not count up, except the trust card's score (#141), which counts up with its ring.
- Every load starts at the top with no `#hash` (inline script in `src/app/layout.tsx`). In-page links (`#section`) scroll without writing the hash; links that leave the site open in a new tab (`linkProps` in `src/lib/utils.ts`). An address that names a section (`/#lookup`, used by the 404 page's header) skips the intro and jumps to that section.
- The intro and the hero's motion-pending state apply only on `/`.
- Check motion in a production build (`bun run build`, then serve `out/`), not in dev.

| Moment | How often | Motion |
|---|---|---|
| Intro | Every load | A coin morphs into the mark, "Hireling" rises, then the dark splits into flutes that thin out from the centre while the hero plays (`src/modules/landing/intro`) |
| Hero on load | Once per visit | Words rise, text fades up, cards rise with a stagger |
| Header after 20 px | Every scroll | A glass pill fades in behind the row (350 ms ease-out in, 450 ms `ease` out so it does not vanish at once); nothing moves |
| Section enters | Once per section | Heading words rise; cards fade in with a 30 px rise |
| Coin image | Once | Opens with a clip-path (1.6 s, ease-out) |
| Hire path | Once | Draws itself (clip-path, 2.4 s, ease-out) |
| Collateral pillars | Once | Rise from their base (clip-path, 1.6 s, staggered) |
| Decorative glows and coins | Scrubbed | Parallax |
| Trust card (`TrustResult.tsx`) | Each result | The score ring draws from 0 and the number counts up with it, 600 ms, ease-out cubic, one rAF loop writing the DOM (`useReveal`); static with reduced motion |
| Theme switch | On click | The new theme fills the screen rib by rib (16.36 px ribs, each opening from its centre with ease-out), starting at the toggle, 900 ms. View Transitions plus a clip-path from `ribWipe` in `src/lib/motion.ts` (`ThemeToggle.tsx`); switches at once without View Transitions or with reduced motion |
| Fluted glass (hero, sections, 404) | While the cursor moves | The ribs bow around the cursor and drag a little with its speed, then straighten once it rests. WebGL in `FluteField.tsx`; only with a fine pointer and motion allowed, otherwise the CSS ribs stay. Draws only while something changes and the field is on screen |
