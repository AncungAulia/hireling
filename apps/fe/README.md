# Hireling web app

The landing page of Hireling and, if gnoweb TxLinks cannot attach `-send`, a small UI for paid actions. A static Next.js site that reads the chain through `vm/qeval`. Rules for contributors: [`CLAUDE.md`](CLAUDE.md) and [`docs/ui-profile.md`](docs/ui-profile.md).

## Stack

Next.js (App Router, static export), TypeScript strict, Tailwind CSS 4, shadcn/ui on Base UI, TanStack Query, zod, Vitest and Testing Library. bun is the only package manager.

## Run it

```bash
cp .env.example .env.local   # fill NEXT_PUBLIC_HIRELING_REALM with the deployed realm path
bun install
bun run dev
```

Scripts: `dev`, `typecheck`, `lint`, `test`, `build`, `format`.

## Folder map

```
src/app          routes only, tokens.css, globals.css
src/modules      one folder per domain (landing, profiles, jobs, params)
src/components   ui (shadcn), shared
src/lib          env, format, gnoClient, qeval
```
