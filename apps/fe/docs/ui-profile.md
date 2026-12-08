# UI profile

Per-project values the UI rules of the `frontend-starter-kit` skill refer to. It lives in `apps/fe/docs/` and not in `/docs/`, because `/docs/` belongs to Ancung.

| Field                                | Value                                                                                                                                                                     |
| ------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| UI language and form of address      | English, plain, second person                                                                                                                                             |
| Brand color / text color on it       | `#3D4EF5` dark, `#2233D9` light / `#FFFFFF` (`--primary`, `--on-primary` in `src/app/tokens.css`)                                                                         |
| Font                                 | Plus Jakarta Sans for text, JetBrains Mono for addresses, amounts and code                                                                                                |
| Theme                                | Dark (default) and light, switched by `data-theme` on `<html>`                                                                                                            |
| Breakpoints                          | Mobile below 768 px, tablet 768 to 1279 px, desktop from 1280 px. Reference widths 390, 834 and 1440                                                                      |
| Number format                        | `1,234.5` (`en-US`)                                                                                                                                                       |
| Currency format                      | GNOT with the unit: `1.5 GNOT`, `0.1 GNOT`, `1,234 GNOT`. Chain amounts are bigint ugnot (1 GNOT = 1,000,000 ugnot), never floats                                         |
| Date and time format                 | `Jan 1, 1970, 12:00 AM UTC`                                                                                                                                               |
| Time zone                            | `UTC` (pinned in `src/lib/format.ts`)                                                                                                                                     |
| Units in use                         | GNOT, ugnot                                                                                                                                                               |
| Glossary (one concept, one term)     | Vouch, Voucher (never "backer"), Self-stake, Locked stake, Trust score, Hire, Dispute, Guild Hall                                                                         |
| Component library                    | shadcn/ui on Base UI (`base-nova`)                                                                                                                                        |
| Design source / may it be edited?    | `design/hireling.pen` (pen.dev), read only for this app. Tokens: `design/tokens.css`, copied byte for byte to `src/app/tokens.css` and pinned by `src/app/tokens.test.ts` |
| Backend messages safe to show as-is? | No. Only panics that start with `hireling: ` may be shown, through `mapTxError` (wallet task). Reads show their own copy for the network, panic and format errors         |

Honest data: figures that are not read from the chain are labelled "Example" exactly as the design frames do. Anything presented as live comes from the chain and has loading, empty and error states.
