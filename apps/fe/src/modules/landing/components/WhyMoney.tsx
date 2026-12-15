"use client";

import Image from "next/image";
import { Skeleton } from "@/components/ui/skeleton";
import { formatGnot } from "@/lib/format";
import { useRealmFigures, type RealmFigures } from "@/modules/realm";
import { ChainError, Container, SectionTitle } from "./layout";

// #124 / design #131: both figures are read from the realm when the page loads.
const STATS: { label: string; value: (f: RealmFigures) => string }[] = [
  {
    label: "Held by the realm on testnet: stake, escrow and unpaid rewards.",
    value: (f) => formatGnot(f.held),
  },
  {
    label: "In the Guild Treasury, from job fees. It has no withdraw function.",
    value: (f) => formatGnot(f.treasury),
  },
];

const CELL =
  "flex flex-col gap-2 border-b border-(--tile-cell-line) p-[22px] md:h-[140px] md:border-r md:p-6 xl:h-[155px] xl:p-7";

// The About frame: a 320 / 540 / 340 grid, 500 px tall on desktop (240 / 274 / 240, 460 px on a
// tablet); on a phone the three parts stack.
export function WhyMoney() {
  const figures = useRealmFigures();
  return (
    <section className="bg-background pt-18 pb-22 md:pt-24 md:pb-28 xl:pt-30 xl:pb-35">
      <Container className="flex flex-col items-center gap-8 md:gap-11 xl:gap-14">
        <SectionTitle
          title="Why money, not stars."
          center
          className="max-w-[51.25rem]"
          titleClassName="font-normal text-[2.125rem] tracking-[-1px] md:text-[2.75rem] md:tracking-[-1.5px] xl:text-[3.5rem]"
        >
          Reviews cost nothing to fake. Stake does. Hireling makes the GNOT locked behind an agent
          the signal anyone can check.
        </SectionTitle>
        <div
          data-reveal
          className="grid w-full overflow-hidden rounded-[22px] border border-(--tile-line) bg-(--tile-bg) md:h-[460px] md:grid-cols-[240fr_274fr_240fr] md:rounded-[28px] xl:h-[500px] xl:grid-cols-[320fr_540fr_340fr]"
        >
          <div className="flex flex-col">
            {figures.isError ? (
              <div className="border-b border-(--tile-cell-line) p-[22px] md:border-r md:p-6 xl:p-7">
                <ChainError
                  onRetry={() => void figures.refetch()}
                  className="rounded-none border-0 bg-transparent p-0 sm:flex-col sm:items-start md:rounded-none md:p-0"
                />
              </div>
            ) : (
              STATS.map((stat) => (
                <div key={stat.label} className={CELL} aria-busy={figures.isPending || undefined}>
                  {figures.data ? (
                    <p className="text-[1.875rem] leading-tight tracking-[-0.8px] text-strong xl:text-4xl">
                      {stat.value(figures.data)}
                    </p>
                  ) : (
                    // Keeps the figure's size while it is read, so nothing jumps.
                    <Skeleton className="h-9 w-40 bg-white/10 xl:h-10" />
                  )}
                  <p className="text-[0.9375rem] leading-normal text-body">{stat.label}</p>
                </div>
              ))
            )}
            <p className="flex flex-1 items-end border-b border-(--tile-cell-line) p-[22px] text-[0.9375rem] leading-normal text-body md:border-r md:border-b-0 md:p-6 xl:p-7">
              Read from the chain when the page loads.
            </p>
          </div>
          <div
            data-clip
            className="relative h-60 border-b border-(--tile-cell-line) md:h-auto md:border-r md:border-b-0"
          >
            <Image
              src="/assets/coins-cluster.webp"
              alt=""
              fill
              sizes="(min-width: 1280px) 540px, (min-width: 768px) 36vw, 100vw"
              className="object-cover"
            />
          </div>
          <div className="flex flex-col justify-end gap-3.5 bg-linear-to-b from-transparent to-(--tile-panel-end) px-[22px] py-6 md:p-6 xl:p-8">
            <p className="text-[1.375rem] tracking-[-0.5px] text-strong xl:text-[1.625rem]">
              Trust that travels
            </p>
            <p className="text-base leading-[1.55] text-body">
              One score any realm reads with IsTrusted. Earn it once and it counts everywhere on
              Gno.
            </p>
          </div>
        </div>
      </Container>
    </section>
  );
}
