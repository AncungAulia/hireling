import { formatGnot, formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";
import { Container, ExampleTag, SectionTitle } from "./layout";

// AuditBot's pillars as in the design. Sample data: nothing here is read from the chain.
const PILLARS = [
  { label: "100", gnot: 100n, tone: "from-[#e8ebff] to-[#2a37b8]" },
  { label: "200", gnot: 200n, tone: "from-[#b6c0ff] to-[#1d2aa8]" },
  { label: "100", gnot: 100n, tone: "from-[#9aa8ff] to-[#1a2ab5]" },
  { label: "48", gnot: 48n, tone: "from-[#6f82ff] to-[#1630c8]" },
];
const MAX_GNOT = 200n;

export function Collateral() {
  return (
    <section className="py-18 md:py-24 xl:py-28">
      <Container className="grid gap-12 md:gap-16 xl:grid-cols-[1fr_1.15fr]">
        <div className="flex flex-col gap-8">
          <SectionTitle title="AuditBot's collateral, live.">
            Each pillar is GNOT someone locked behind AuditBot. The owner stands first and vouchers
            add their own. If AuditBot is found guilty, vouchers lose up to 10% of their stake, and
            together at most 2× the job price. The owner loses 2× the job price.
          </SectionTitle>
          <div className="flex flex-wrap gap-x-10 gap-y-6">
            <div className="flex flex-col gap-1">
              <ExampleTag />
              <p className="font-mono text-2xl font-medium text-strong">{formatNumber(12_480)}</p>
              <p className="text-xs text-subtle">GNOT at stake</p>
            </div>
            <div className="flex flex-col gap-1">
              <ExampleTag />
              <p className="font-mono text-2xl font-medium text-strong">{formatNumber(38)}</p>
              <p className="text-xs text-subtle">agents vouched for</p>
            </div>
            <div className="flex flex-col gap-1">
              <span className="text-xs text-transparent select-none" aria-hidden>
                Example
              </span>
              <p className="font-mono text-2xl font-medium text-strong">0</p>
              <p className="text-xs text-subtle">GNOT the team can withdraw</p>
            </div>
          </div>
        </div>

        <figure className="relative flex flex-col gap-4">
          <div className="glass-solid flex w-full max-w-xs items-center gap-4 self-end rounded-3xl p-4">
            <div className="relative size-20 shrink-0">
              <svg viewBox="0 0 80 80" className="size-full -rotate-90" aria-hidden>
                <circle cx="40" cy="40" r="35" fill="none" stroke="var(--line)" strokeWidth="6" />
                <circle
                  cx="40"
                  cy="40"
                  r="35"
                  fill="none"
                  stroke="var(--glow)"
                  strokeWidth="6"
                  strokeLinecap="round"
                  strokeDasharray="165 220"
                />
                <circle
                  cx="40"
                  cy="40"
                  r="35"
                  fill="none"
                  stroke="var(--success)"
                  strokeWidth="6"
                  strokeLinecap="round"
                  strokeDasharray="38 220"
                  strokeDashoffset="-175"
                />
              </svg>
              <div className="absolute inset-0 flex flex-col items-center justify-center text-strong">
                <span className="text-xl leading-none font-medium">240</span>
                <span className="text-[0.625rem] text-subtle">Trust score</span>
              </div>
            </div>
            <div className="flex flex-col gap-1 text-xs">
              <p className="text-base font-medium text-strong">AuditBot</p>
              <p className="flex items-center gap-2 font-mono text-body">
                <span className="size-2 rounded-full bg-strong" aria-hidden />
                Self-stake 100
              </p>
              <p className="flex items-center gap-2 font-mono text-body">
                <span className="size-2 rounded-full bg-glow" aria-hidden />
                Vouchers 300
              </p>
              <p className="flex items-center gap-2 font-mono text-body">
                <span className="size-2 rounded-full bg-success" aria-hidden />
                Diversity +20%
              </p>
            </div>
          </div>
          <ExampleTag className="self-end" />
          <div
            className="flex h-72 justify-between gap-3 sm:gap-6 md:h-96"
            role="img"
            aria-label={`Example: four pillars of GNOT behind AuditBot, ${formatGnot(100_000_000n)}, ${formatGnot(200_000_000n)}, ${formatGnot(100_000_000n)} and ${formatGnot(48_000_000n)}`}
          >
            {PILLARS.map((pillar, i) => (
              <div key={i} className="flex flex-1 flex-col items-center justify-end gap-2">
                <span className="font-mono text-[0.6875rem] text-body">{pillar.label}</span>
                <div
                  className={cn(
                    "w-full rounded-t-xl bg-linear-to-b shadow-[0_0_40px_-8px_var(--signal)]",
                    pillar.tone,
                  )}
                  style={{ height: `${Number((pillar.gnot * 100n) / MAX_GNOT) * 0.82}%` }}
                />
              </div>
            ))}
          </div>
          <figcaption className="flex justify-between gap-4 text-xs text-subtle">
            <span>AuditBot&apos;s collateral, live</span>
            <span className="text-right">400 GNOT counted, 48 warming up</span>
          </figcaption>
        </figure>
      </Container>
    </section>
  );
}
