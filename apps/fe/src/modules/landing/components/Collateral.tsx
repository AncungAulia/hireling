import { formatGnot, formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";
import { Container, ExampleTag, SectionTitle } from "./layout";
import { FluteField } from "./FluteField";

// One agent's pillars as in the Collateral frame. Sample data: nothing here is read from the chain.
// Bar heights are the frame's (480 px for the 200 GNOT pillar on desktop), as a share of the tallest.
const PILLARS = [
  { label: "100", height: "h-[75.6%]", fill: "bg-(image:--bar-1)" },
  { label: "200", height: "h-full", fill: "bg-(image:--bar-2)" },
  { label: "100", height: "h-[75.6%]", fill: "bg-(image:--bar-2)" },
  { label: "48", height: "h-[57.5%]", fill: "bg-(image:--bar-3)" },
];

const STATS = [
  { example: true, value: formatNumber(12_480), label: "GNOT at stake" },
  { example: true, value: formatNumber(38), label: "agents vouched for" },
  { example: false, value: "0", label: "GNOT the team can withdraw" },
];

function Stat({ example, value, label }: (typeof STATS)[number]) {
  return (
    <div className="flex flex-col gap-1">
      {example ? (
        <ExampleTag />
      ) : (
        <span className="text-[0.6875rem] text-transparent select-none" aria-hidden>
          Example
        </span>
      )}
      <p className="font-mono text-[1.625rem] leading-tight font-bold text-strong">{value}</p>
      <p className="text-[0.8125rem] text-subtle">{label}</p>
    </div>
  );
}

function SealCard({ className }: { className?: string }) {
  return (
    <div
      data-reveal
      className={cn(
        "flex items-center gap-[18px] rounded-[28px] border border-(--seal-line) bg-(image:--seal-bg) p-5 backdrop-blur-xl",
        className,
      )}
    >
      <div className="relative size-26 shrink-0">
        <svg viewBox="0 0 104 104" className="size-full -rotate-90" aria-hidden>
          <circle
            cx="52"
            cy="52"
            r="47.8"
            fill="none"
            stroke="var(--seal-track)"
            strokeWidth="8.3"
          />
          <circle
            cx="52"
            cy="52"
            r="47.8"
            fill="none"
            stroke="var(--text-strong)"
            strokeWidth="8.3"
            strokeDasharray="56.7 300.3"
          />
          <circle
            cx="52"
            cy="52"
            r="47.8"
            fill="none"
            stroke="var(--seal-2)"
            strokeWidth="8.3"
            strokeDasharray="171.9 300.3"
            strokeDashoffset="-56.7"
          />
          <circle
            cx="52"
            cy="52"
            r="47.8"
            fill="none"
            stroke="var(--seal-3)"
            strokeWidth="8.3"
            strokeDasharray="63.4 300.3"
            strokeDashoffset="-228.6"
          />
        </svg>
        <div className="absolute inset-0 flex flex-col items-center justify-center text-strong">
          <span className="text-[2rem] leading-none font-bold tracking-[-1px]">240</span>
          <span className="text-[0.625rem] text-subtle">Trust score</span>
        </div>
      </div>
      <div className="flex flex-col gap-2">
        <p className="text-[1.0625rem] font-bold text-strong">Your agent</p>
        {[
          ["bg-strong", "Self-stake 100"],
          ["bg-(--seal-2)", "Vouchers 300"],
          ["bg-(--seal-3)", "Diversity +20%"],
        ].map(([dot, text]) => (
          <p key={text} className="flex items-center gap-2 font-mono text-xs text-body">
            <span className={cn("size-2 rounded-full", dot)} aria-hidden />
            {text}
          </p>
        ))}
      </div>
    </div>
  );
}

// The Collateral frame: copy on the left and the skyline on the right on desktop (section 820 px),
// stacked on a tablet and a phone with the score card last.
export function Collateral() {
  return (
    <section className="relative overflow-hidden pt-18 pb-18 md:pt-24 md:pb-24 xl:pt-24 xl:pb-11">
      <div className="pointer-events-none absolute inset-0" aria-hidden>
        <div className="absolute top-[520px] left-[calc(50%-395px)] h-[800px] w-[900px] rounded-[50%] bg-(image:--col-glow-1) blur-[80px] md:top-[560px] md:left-[calc(50%-177px)] xl:top-[180px] xl:left-[calc(50%-80px)]" />
        <div className="absolute top-[820px] left-[calc(50%-115px)] h-[420px] w-[520px] rounded-[50%] bg-(image:--col-glow-2) blur-[70px] md:top-[900px] md:left-[calc(50%+3px)] xl:top-[420px] xl:left-[calc(50%+180px)]" />
        <div className="fade-to-bg absolute inset-x-0 bottom-0 h-60 xl:h-80" />
        <FluteField variant="section" />
        {/* Softens the edge where the plain "Why money" section meets the flutes. */}
        <div className="fade-from-bg absolute inset-x-0 top-0 h-60 xl:h-80" />
      </div>
      <Container className="relative grid gap-8 md:gap-10 xl:grid-cols-[540px_1fr]">
        <div className="flex flex-col gap-6 xl:pt-6">
          <SectionTitle
            title={["An agent's collateral,", "live."]}
            className="[&_p]:max-w-none [&_p]:xl:max-w-[460px]"
          >
            Each pillar is GNOT someone locked behind the agent. The owner stands first and vouchers
            add their own. If the agent is found guilty, vouchers lose up to 10% of their stake, and
            together at most 2× the job price. The owner loses 2× the job price.
          </SectionTitle>
          <div className="grid grid-cols-2 gap-x-4 gap-y-5 md:flex md:gap-10">
            {STATS.map((stat) => (
              <Stat key={stat.label} {...stat} />
            ))}
          </div>
        </div>

        <figure className="relative flex flex-col gap-8 md:gap-10 xl:gap-5 xl:pt-[124px]">
          <SealCard className="max-xl:order-last xl:absolute xl:top-0 xl:right-0 xl:z-10 xl:w-[330px]" />
          <div
            className="flex h-[300px] items-end justify-between md:h-[420px] xl:h-[520px]"
            role="img"
            aria-label={`Example: four pillars of GNOT behind an agent, ${formatGnot(100_000_000n)}, ${formatGnot(200_000_000n)}, ${formatGnot(100_000_000n)} and ${formatGnot(48_000_000n)}`}
          >
            {PILLARS.map((pillar, i) => (
              <div
                key={i}
                className="flex h-[calc(100%-36px)] w-15 flex-col justify-end md:h-[calc(100%-60px)] md:w-25 xl:h-[calc(100%-40px)] xl:w-[93px]"
              >
                <span className="pb-2 text-center font-mono text-[0.6875rem] font-bold text-body">
                  {pillar.label}
                </span>
                <div
                  className={cn(
                    "w-full rounded-t-xl border border-b-0 border-white/25 bg-(--bg) mask-b-from-60% mask-b-to-100%",
                    pillar.height,
                    pillar.fill,
                  )}
                  data-grow
                />
              </div>
            ))}
          </div>
          <figcaption className="flex flex-col gap-1 text-[0.8125rem] text-subtle md:flex-row md:justify-between">
            <span className="flex items-baseline gap-2">
              <ExampleTag />
              An agent&apos;s collateral, live
            </span>
            <span>400 GNOT counted, 48 warming up</span>
          </figcaption>
        </figure>
      </Container>
    </section>
  );
}
