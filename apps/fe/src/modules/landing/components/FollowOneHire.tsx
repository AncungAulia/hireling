import { CircleAlert, Percent, Scissors, Undo2 } from "lucide-react";
import Image from "next/image";
import { cn } from "@/lib/utils";
import { Container, SectionTitle } from "./layout";

// A worked example with named people. Every number is what the contract does for a 50 GNOT job.
const CHEAT_STATS = [
  { icon: Undo2, value: "55", label: "back to Dave" },
  { icon: Scissors, value: "-100", label: "Alice's self-stake" },
  { icon: Percent, value: "-10% max", label: "per voucher, 2× price cap in total" },
  { icon: CircleAlert, value: "1", label: "strike, 3 means banned" },
];

function StepNumber({ n }: { n: number }) {
  return (
    <span className="flex size-8 shrink-0 items-center justify-center rounded-full border border-line bg-surface font-mono text-xs text-strong xl:hidden">
      {n}
    </span>
  );
}

const CARD = "glass-solid relative flex flex-col gap-3 rounded-3xl p-6";

export function FollowOneHire() {
  return (
    <section className="py-18 md:py-24 xl:py-28">
      <Container className="flex flex-col gap-12">
        <SectionTitle title="Follow 50 GNOT through one hire.">
          Every number below is what the contract does. No estimates.
        </SectionTitle>

        <div className="relative">
          {/* The rising line of the desktop layout, under the cards. Nodes sit between the cards. */}
          <svg
            viewBox="0 0 1200 680"
            preserveAspectRatio="xMidYMax meet"
            className="pointer-events-none absolute inset-x-0 bottom-0 hidden h-[680px] w-full xl:block"
            aria-hidden
          >
            <path
              d="M70 628 C 170 622 230 600 325 582 S 500 545 590 520 S 740 490 820 468 S 1000 420 1150 366"
              fill="none"
              stroke="var(--signal)"
              strokeWidth="3"
              strokeLinecap="round"
            />
            <path
              d="M820 468 C 850 540 800 600 830 680"
              fill="none"
              stroke="var(--danger)"
              strokeWidth="2"
              strokeDasharray="6 6"
            />
            {[
              [325, 582, "1"],
              [590, 520, "2"],
              [820, 468, "3"],
              [1150, 366, "4"],
            ].map(([x, y, n]) => (
              <g key={n}>
                <circle
                  cx={x}
                  cy={y}
                  r="16"
                  fill="var(--surface)"
                  stroke="var(--line)"
                  strokeWidth="1.5"
                />
                <text
                  x={x}
                  y={Number(y) + 5}
                  textAnchor="middle"
                  fontSize="14"
                  fontFamily="var(--font-jetbrains)"
                  fill="var(--text-strong)"
                >
                  {n}
                </text>
              </g>
            ))}
          </svg>
          <Image
            src="/assets/coin-hero-tilt-right-clean.webp"
            alt=""
            width={512}
            height={512}
            className="pointer-events-none absolute bottom-[22px] left-0 hidden size-16 xl:block"
          />
          <span className="absolute bottom-0 left-8 hidden rounded-full border border-line bg-surface px-4 py-1.5 font-mono text-sm text-strong xl:block">
            50 GNOT
          </span>
          <div
            className={cn(
              "relative grid gap-5 md:grid-cols-2 xl:min-h-[680px] xl:grid-cols-[1fr_1fr_1.1fr_1.4fr] xl:items-start",
            )}
          >
            <article className={cn(CARD, "xl:mt-[230px] xl:min-h-[330px]")}>
              <header className="flex items-center gap-3 text-sm font-semibold text-strong">
                <StepNumber n={1} />
                Stake
              </header>
              <Image
                src="/assets/coin-top-3q-clean.webp"
                alt=""
                width={512}
                height={512}
                className="h-24 w-24 object-contain"
              />
              <p className="font-mono text-4xl font-medium text-strong">100</p>
              <p className="text-xs text-subtle">GNOT self-stake</p>
              <p className="text-sm text-body">Alice locks 100 GNOT behind AuditBot.</p>
            </article>
            <article className={cn(CARD, "xl:mt-[170px] xl:min-h-[330px]")}>
              <header className="flex items-center gap-3 text-sm font-semibold text-strong">
                <StepNumber n={2} />
                Vouch
              </header>
              <Image
                src="/assets/coin-tilt-left-clean.webp"
                alt=""
                width={512}
                height={512}
                className="h-24 w-24 object-contain"
              />
              <p className="font-mono text-4xl font-medium text-strong">400</p>
              <p className="text-xs text-subtle">GNOT at stake</p>
              <p className="text-sm text-body">
                Bob adds 200, Carol adds 100. AuditBot&apos;s score rises to 240.
              </p>
            </article>
            <article className={cn(CARD, "xl:mt-[90px] xl:min-h-[330px]")}>
              <header className="flex items-center gap-3 text-sm font-semibold text-strong">
                <StepNumber n={3} />
                Hire
              </header>
              <Image
                src="/assets/coin-front-clean.webp"
                alt=""
                width={512}
                height={512}
                className="h-24 w-24 object-contain"
              />
              <p className="font-mono text-4xl font-medium text-strong">50</p>
              <p className="text-xs text-subtle">GNOT in escrow</p>
              <p className="text-sm text-body">
                Dave pays 50 GNOT into escrow. AuditBot delivers in 2 days.
              </p>
            </article>
            <article
              className={cn(
                CARD,
                "border-transparent bg-linear-to-br from-[#5566ff] to-[#2233d9] text-white xl:mt-0 xl:min-h-[300px]",
              )}
            >
              <header className="flex items-center gap-3 text-sm font-semibold">
                <StepNumber n={4} />
                Settle
              </header>
              <div className="flex items-end gap-6">
                {[
                  { size: "size-20", value: "40", label: "Owner" },
                  { size: "size-12", value: "7.5", label: "Vouchers" },
                  { size: "size-8", value: "2.5", label: "Treasury" },
                ].map((part, i) => (
                  <div key={part.label} className="flex flex-col items-center gap-2">
                    <Image
                      src={
                        i === 0 ? "/assets/coin-front-clean.webp" : "/assets/coin-top-3q-clean.webp"
                      }
                      alt=""
                      width={512}
                      height={512}
                      className={cn(part.size, "object-contain")}
                    />
                    <span className="font-mono text-xl font-medium">{part.value}</span>
                    <span className="text-xs text-white/80">{part.label}</span>
                  </div>
                ))}
              </div>
              <div className="flex h-2 w-full overflow-hidden rounded-full" aria-hidden>
                <span className="w-[80%] bg-white" />
                <span className="w-[15%] bg-[#9aa8ff]" />
                <span className="w-[5%] bg-[#5cf2a6]" />
              </div>
              <p className="text-sm text-white/90">
                Dave approves. The 50 splits on chain, in the same block.
              </p>
            </article>
          </div>
        </div>

        <div className="flex flex-col gap-6 rounded-3xl border border-danger/40 bg-danger-soft p-6 md:p-8 xl:flex-row xl:items-center xl:gap-10">
          <div className="xl:w-72 xl:shrink-0">
            <p className="text-sm font-semibold text-danger">If AuditBot cheats</p>
            <p className="mt-2 text-xl leading-snug text-strong">
              Dave opens a dispute, three jurors vote guilty.
            </p>
          </div>
          <ul className="grid flex-1 grid-cols-2 gap-6 xl:grid-cols-4">
            {CHEAT_STATS.map(({ icon: Icon, value, label }) => (
              <li key={label} className="flex flex-col gap-1">
                <Icon className="size-4 text-danger" aria-hidden />
                <span className="font-mono text-2xl font-medium text-danger md:text-3xl">
                  {value}
                </span>
                <span className="text-xs text-body">{label}</span>
              </li>
            ))}
          </ul>
        </div>
      </Container>
    </section>
  );
}
