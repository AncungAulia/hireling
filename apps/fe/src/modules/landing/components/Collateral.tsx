"use client";

import { Skeleton } from "@/components/ui/skeleton";
import { env } from "@/lib/env";
import { formatGnot, formatGnotAmount, formatNumber } from "@/lib/format";
import { cn } from "@/lib/utils";
import { useProfile, type Profile } from "@/modules/profiles";
import { ChainError, Container, SectionTitle } from "./layout";
import { FluteField } from "./FluteField";

// #124 / design #131: the demo agent's collateral, read from ProfileJSON when the page loads. Two
// bars only: the owner's self-stake and the active vouched stake. Per-voucher amounts and warm-up
// stake have no read function, so they are not drawn.

const CIRCUMFERENCE = 300.3; // 2π × 47.8, the ring of the Seal frame

/**
 * The ring splits the score the way the formula builds it: floor(sqrt(G) × (10 + N)). The share
 * N / (10 + N) comes from diversity; the rest is split between self-stake and vouched stake by
 * their part of G. Exported for its test.
 */
export function ringSegments(p: Pick<Profile, "selfStake" | "activeVouched" | "diverseVouchers">) {
  const total = p.selfStake + p.activeVouched;
  const diversity = p.diverseVouchers / (10 + p.diverseVouchers);
  const stakeShare = 1 - diversity;
  const self = total === 0n ? 0 : (Number(p.selfStake) / Number(total)) * stakeShare;
  const vouched = total === 0n ? 0 : stakeShare - self;
  const len = (share: number) => +(share * CIRCUMFERENCE).toFixed(1);
  return { self: len(self), vouched: len(vouched), diversity: len(total === 0n ? 0 : diversity) };
}

function Stat({ value, label }: { value: React.ReactNode; label: string }) {
  return (
    <div className="flex flex-col gap-1">
      <div className="font-mono text-[1.625rem] leading-tight font-bold text-strong">{value}</div>
      <p className="text-[0.8125rem] text-subtle">{label}</p>
    </div>
  );
}

const statSkeleton = <Skeleton className="h-8 w-12 bg-white/10" />;

function SealCard({ profile, className }: { profile: Profile | undefined; className?: string }) {
  const seg = profile ? ringSegments(profile) : null;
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
          {seg && (
            <>
              <circle
                cx="52"
                cy="52"
                r="47.8"
                fill="none"
                stroke="var(--text-strong)"
                strokeWidth="8.3"
                strokeDasharray={`${seg.self} ${CIRCUMFERENCE}`}
              />
              <circle
                cx="52"
                cy="52"
                r="47.8"
                fill="none"
                stroke="var(--seal-2)"
                strokeWidth="8.3"
                strokeDasharray={`${seg.vouched} ${CIRCUMFERENCE}`}
                strokeDashoffset={-seg.self}
              />
              <circle
                cx="52"
                cy="52"
                r="47.8"
                fill="none"
                stroke="var(--seal-3)"
                strokeWidth="8.3"
                strokeDasharray={`${seg.diversity} ${CIRCUMFERENCE}`}
                strokeDashoffset={-(seg.self + seg.vouched)}
              />
            </>
          )}
        </svg>
        <div className="absolute inset-0 flex flex-col items-center justify-center text-strong">
          {profile ? (
            <span className="text-[2rem] leading-none font-bold tracking-[-1px]">
              {formatNumber(profile.score)}
            </span>
          ) : (
            <Skeleton className="h-8 w-10 bg-white/10" />
          )}
          <span className="text-[0.625rem] text-subtle">Trust score</span>
        </div>
      </div>
      <div className="flex flex-col gap-2">
        <p className="text-[1.0625rem] font-bold text-strong">{profile?.name ?? "Auditor"}</p>
        {[
          ["bg-strong", profile && `Self-stake ${formatGnotAmount(profile.selfStake)}`],
          ["bg-(--seal-2)", profile && `Vouchers ${formatGnotAmount(profile.activeVouched)}`],
          ["bg-(--seal-3)", profile && `Diversity +${profile.diverseVouchers * 10}%`],
        ].map(([dot, label], i) => (
          <div key={i} className="flex items-center gap-2 font-mono text-xs text-body">
            <span className={cn("size-2 rounded-full", dot)} aria-hidden />
            {label ?? <Skeleton className="h-3 w-24 bg-white/10" />}
          </div>
        ))}
      </div>
    </div>
  );
}

/** Two bars, Owner and Vouchers, as a share of the larger. A zero bar keeps its place and label. */
function Bars({ profile }: { profile: Profile | undefined }) {
  const owner = profile?.selfStake ?? 0n;
  const vouched = profile?.activeVouched ?? 0n;
  const max = owner > vouched ? owner : vouched;
  const pct = (v: bigint) => (max === 0n ? 0 : Math.round((Number(v) / Number(max)) * 1000) / 10);
  const bars = [
    { label: "Owner", value: owner, fill: "bg-(image:--bar-1)" },
    { label: "Vouchers", value: vouched, fill: "bg-(image:--bar-2)" },
  ];
  return (
    <div
      className="flex h-[300px] items-end justify-around md:h-[420px] xl:h-[520px]"
      role="img"
      aria-label={
        profile
          ? `${profile.name}'s collateral: ${formatGnot(owner)} from the owner, ${formatGnot(vouched)} from vouchers`
          : "Reading the collateral from the chain"
      }
    >
      {bars.map((bar) => (
        <div
          key={bar.label}
          className="flex h-[calc(100%-36px)] w-15 flex-col justify-end md:h-[calc(100%-60px)] md:w-25 xl:h-[calc(100%-40px)] xl:w-[93px]"
        >
          {profile ? (
            <>
              <span className="pb-2 text-center font-mono text-[0.6875rem] font-bold whitespace-nowrap text-body">
                {bar.label} {formatGnotAmount(bar.value)}
              </span>
              {bar.value === 0n ? (
                <div className="h-px w-full bg-white/25" />
              ) : (
                <div
                  className={cn(
                    "w-full rounded-t-xl border border-b-0 border-white/25 bg-(--bg) mask-b-from-60% mask-b-to-100%",
                    bar.fill,
                  )}
                  style={{ height: `${pct(bar.value)}%` }}
                  data-grow
                />
              )}
            </>
          ) : (
            <Skeleton
              className={cn(
                "w-full rounded-t-xl rounded-b-none bg-white/10",
                bar.label === "Owner" ? "h-1/3" : "h-2/3",
              )}
            />
          )}
        </div>
      ))}
    </div>
  );
}

// The Collateral frame: copy on the left and the skyline on the right on desktop (section 820 px),
// stacked on a tablet and a phone with the score card last.
export function Collateral() {
  const query = useProfile(env.demoAgent);
  const profile = query.data ?? undefined;
  // No demo agent configured (NEXT_PUBLIC_DEMO_AGENT empty) or no profile at that address: say the
  // figures cannot be shown. Never a sample number.
  const missing = env.demoAgent === null || query.data === null;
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
            title={["Auditor's collateral,", "live."]}
            className="[&_p]:max-w-none [&_p]:xl:max-w-[460px]"
          >
            Two bars, read from the chain: the GNOT Auditor&apos;s owner locked, and the GNOT
            vouchers locked behind it. If Auditor is found guilty, vouchers lose up to 10% of their
            stake, and together at most 2× the job price. The owner loses 2× the job price.
          </SectionTitle>
          {query.isError || missing ? (
            <ChainError onRetry={missing ? undefined : () => void query.refetch()} />
          ) : (
            <div className="grid grid-cols-2 gap-x-4 gap-y-5 md:flex md:gap-10">
              <Stat
                value={
                  profile
                    ? formatGnotAmount(profile.selfStake + profile.activeVouched)
                    : statSkeleton
                }
                label="GNOT at stake"
              />
              <Stat
                value={profile ? formatNumber(profile.diverseVouchers) : statSkeleton}
                label="vouchers counted"
              />
              <Stat value="0" label="GNOT the team can withdraw" />
            </div>
          )}
        </div>

        {!(query.isError || missing) && (
          <figure className="relative flex flex-col gap-8 md:gap-10 xl:gap-5 xl:pt-[124px]">
            <SealCard
              profile={profile}
              className="max-xl:order-last xl:absolute xl:top-0 xl:right-0 xl:z-10 xl:w-[330px]"
            />
            <Bars profile={profile} />
            <figcaption className="flex flex-col gap-1 text-[0.8125rem] text-subtle md:flex-row md:justify-between">
              <span>{profile?.name ?? "Auditor"}&apos;s collateral, live</span>
              {profile && (
                <span>
                  {formatGnot(profile.selfStake + profile.activeVouched)} counted,{" "}
                  {formatNumber(profile.diverseVouchers)}{" "}
                  {profile.diverseVouchers === 1 ? "voucher" : "vouchers"}. Score{" "}
                  {formatNumber(profile.score)}.
                </span>
              )}
            </figcaption>
          </figure>
        )}
      </Container>
    </section>
  );
}
