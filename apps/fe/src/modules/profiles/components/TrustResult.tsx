"use client";

import { ArrowUpRight, CircleCheck, Lock, UserRoundX, WifiOff } from "lucide-react";
import { useEffect, useId, useRef } from "react";
import { Button, buttonVariants } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { formatAddress, formatGnot, formatNumber } from "@/lib/format";
import { agentUrl, realmUrl } from "@/lib/gnoweb";
import { cn, linkProps } from "@/lib/utils";
import type { Profile } from "../schemas/profile.schema";
import { ringPercent, snugVerdict, STRIKE_LIMIT } from "./verdict";

export type TrustResultState =
  | { kind: "idle" }
  | { kind: "loading" }
  | { kind: "found"; profile: Profile }
  | { kind: "none" }
  | { kind: "error"; onRetry: () => void };

// Every state shares this frame and grows to fill the space under the form, so the page does not
// jump when the answer arrives.
const FRAME = "flex min-h-47 w-full flex-1 items-center rounded-3xl";
// The white card the found profile uses; the idle state shares it.
const PAPER = "bg-linear-to-b from-[#f4f5fa] to-[#d8dbe8] text-[#0b1033]";

// Dark ink on soft tints: the card is light in both themes (design: Landing · Trust result v2).
const STATUS_STYLES: Record<Profile["status"], string> = {
  active: "bg-[#dcfce7] text-[#15803d]",
  inactive: "bg-[#fef3c7] text-[#b45309]",
  banned: "bg-[#fee2e2] text-[#b91c1c]",
};

/** The v2 card (design: Landing · Trust result v2): white glass on the dark section. */
const CARD =
  "flex w-full flex-col gap-5 rounded-[28px] border-[1.5px] border-white/70 bg-linear-to-b from-white/96 to-white/78 p-[22px] text-[#0b1033] shadow-[inset_0_1px_0_rgba(255,255,255,0.55),0_30px_70px_rgba(2,4,30,0.6)] md:gap-7 md:p-9";
const INK_SOFT = "text-[#4a5275]";
const BONE = "bg-[#0b1033]/8";

/**
 * Arc draw and count-up on reveal, 600 ms. One rAF clock and one curve drive both, so the number
 * and the arc stay together; both are DOM writes, no re-render per frame. Static with reduced
 * motion.
 */
function useReveal(score: number) {
  const arcRef = useRef<SVGCircleElement>(null);
  const numberRef = useRef<HTMLSpanElement>(null);
  useEffect(() => {
    const arc = arcRef.current;
    const number = numberRef.current;
    if (!arc || !number) return;
    if (!window.matchMedia("(prefers-reduced-motion: no-preference)").matches) return;
    const target = ringPercent(score);
    const draw = (eased: number) => {
      arc.style.strokeDasharray = `${target * eased} 100`;
      number.textContent = String(Math.round(score * eased));
    };
    draw(0);
    let start: number | undefined;
    let frame = requestAnimationFrame(function tick(now) {
      start ??= now;
      const t = Math.min((now - start) / 600, 1);
      draw(1 - Math.pow(1 - t, 3));
      if (t < 1) frame = requestAnimationFrame(tick);
    });
    return () => {
      cancelAnimationFrame(frame);
      arc.style.strokeDasharray = `${target} 100`;
      number.textContent = String(score);
    };
  }, [score]);
  return { arcRef, numberRef };
}

/** Score progress from 0 to 100; the number in the middle is the real score. */
function ScoreRing({ score }: { score: number }) {
  const { arcRef, numberRef } = useReveal(score);
  const id = useId();
  return (
    <div className="relative size-26 shrink-0 md:size-37">
      <svg viewBox="0 0 148 148" className="size-full -rotate-90" aria-hidden>
        <defs>
          <linearGradient id={id} x1="0" y1="0" x2="1" y2="1">
            {/* The svg is rotated -90deg, which rotates the gradient too: blue first puts lavender
                at the top right and blue at the bottom left on screen, as in the design. */}
            <stop offset="0" stopColor="#3d4ef5" />
            <stop offset="1" stopColor="#8b7bff" />
          </linearGradient>
        </defs>
        <circle cx="74" cy="74" r="65.86" fill="none" stroke="#e6e8fc" strokeWidth="16.28" />
        <circle
          ref={arcRef}
          cx="74"
          cy="74"
          r="65.86"
          fill="none"
          stroke={`url(#${id})`}
          strokeWidth="16.28"
          pathLength={100}
          strokeDasharray={`${ringPercent(score)} 100`}
        />
      </svg>
      <div className="absolute inset-0 flex flex-col items-center justify-center gap-0.5">
        <span
          ref={numberRef}
          className="text-[2rem] leading-none font-bold tracking-[-1px] tabular-nums md:text-[2.75rem] md:tracking-[-1.5px]"
        >
          {score}
        </span>
        <span className={cn("text-[0.6875rem] md:text-xs", INK_SOFT)}>Trust score</span>
      </div>
    </div>
  );
}

function StakeRow({ label, value }: { label: string; value: string }) {
  return (
    <div className="flex items-center justify-between gap-4">
      <dt className={cn("text-[0.9375rem]", INK_SOFT)}>{label}</dt>
      <dd className="font-mono text-base font-bold tabular-nums">{value}</dd>
    </div>
  );
}

function FoundCard({ profile }: { profile: Profile }) {
  const verdict = snugVerdict(profile.score);
  const VerdictIcon = verdict.passes ? CircleCheck : Lock;
  return (
    <div className={CARD}>
      <div className="flex flex-col gap-5 md:flex-row md:items-center md:gap-9">
        <div className="flex min-w-0 flex-1 items-center gap-[18px] md:gap-9">
          <ScoreRing score={profile.score} />
          <div className="flex min-w-0 flex-col gap-1.5 md:gap-2.5">
            <p className="text-2xl font-semibold tracking-[-0.5px] break-words md:text-[1.875rem]">
              {profile.name}
            </p>
            <p className="font-mono text-sm text-[#2a3157]">{formatAddress(profile.addr)}</p>
            <div className="flex flex-wrap gap-2">
              <span
                className={cn(
                  "inline-flex items-center gap-2 rounded-full px-3.5 py-1.5 text-sm font-semibold",
                  STATUS_STYLES[profile.status],
                )}
              >
                <span className="size-2 rounded-full bg-current" aria-hidden />
                {profile.status}
              </span>
              <span className="hidden rounded-full bg-[#0b1033]/6 px-3.5 py-1.5 text-sm font-semibold text-[#2a3157] capitalize md:inline-block">
                {profile.kind}
              </span>
            </div>
          </div>
        </div>
        <dl className="flex w-full shrink-0 flex-col gap-2.5 md:w-70 md:gap-3">
          <StakeRow
            label="Total stake"
            value={formatGnot(profile.selfStake + profile.activeVouched)}
          />
          <StakeRow label="Owner" value={formatGnot(profile.selfStake)} />
          <StakeRow
            label={`Vouchers (${formatNumber(profile.diverseVouchers)})`}
            value={formatGnot(profile.activeVouched)}
          />
          <StakeRow label="Strikes" value={`${formatNumber(profile.strikes)} of ${STRIKE_LIMIT}`} />
        </dl>
      </div>
      <div className="h-px bg-[#0b1033]/8" aria-hidden />
      <div className="flex flex-col gap-4 md:flex-row md:items-center md:justify-between">
        <div className="flex items-center gap-3">
          <VerdictIcon
            className={cn(
              "size-[22px] shrink-0",
              verdict.passes ? "text-[#15803d]" : "text-[#b45309]",
            )}
            aria-hidden
          />
          <div className="flex flex-col gap-0.5">
            <p className="text-base font-semibold">{verdict.title}</p>
            <p className={cn("text-sm", INK_SOFT)}>{verdict.detail}</p>
          </div>
        </div>
        <a
          href={agentUrl(profile.addr)}
          {...linkProps(agentUrl(profile.addr))}
          className="inline-flex h-12 items-center justify-center gap-2 rounded-full border-[1.2px] border-[#0b1033]/50 px-[22px] text-[0.9375rem] font-semibold text-[#0b1033] transition-colors hover:bg-[#0b1033]/6 focus-visible:ring-2 focus-visible:ring-[#3d4ef5] focus-visible:outline-none"
        >
          Open on gnoweb
          <ArrowUpRight className="size-4" aria-hidden />
        </a>
      </div>
    </div>
  );
}

/** The loading skeleton: same size and layout as the found card, so nothing jumps. */
function LoadingCard() {
  return (
    <div role="status" aria-label="Reading the chain" className={CARD}>
      <div className="flex flex-col gap-5 md:flex-row md:items-center md:gap-9">
        <div className="flex flex-1 items-center gap-[18px] md:gap-9">
          <Skeleton className={cn("size-26 shrink-0 rounded-full md:size-37", BONE)} />
          <div className="flex flex-col gap-2.5">
            <Skeleton className={cn("h-6 w-24", BONE)} />
            <Skeleton className={cn("h-3 w-20", BONE)} />
            <Skeleton className={cn("h-6 w-36 rounded-full", BONE)} />
          </div>
        </div>
        <div className="flex w-full shrink-0 flex-col gap-3 md:w-70">
          {[0, 1, 2, 3].map((i) => (
            <Skeleton key={i} className={cn("h-4 w-full", BONE)} />
          ))}
        </div>
      </div>
      <div className="h-px bg-[#0b1033]/8" aria-hidden />
      <div className="flex flex-col gap-4 md:flex-row md:items-center md:justify-between">
        <div className="flex items-center gap-3">
          <Skeleton className={cn("size-[22px] rounded-full", BONE)} />
          <div className="flex flex-col gap-2">
            <Skeleton className={cn("h-3.5 w-44", BONE)} />
            <Skeleton className={cn("h-3 w-56", BONE)} />
          </div>
        </div>
        <Skeleton className={cn("h-12 w-full rounded-full md:w-44", BONE)} />
      </div>
    </div>
  );
}

function MessageCard({
  icon,
  title,
  description,
  action,
  tone = "neutral",
}: {
  icon: React.ReactNode;
  title: string;
  description: string;
  action: React.ReactNode;
  tone?: "neutral" | "danger";
}) {
  return (
    <div
      className={cn(FRAME, "glass-mist flex-wrap gap-x-5 gap-y-4 rounded-[28px] p-6 sm:px-10")}
      role={tone === "danger" ? "alert" : undefined}
    >
      <div
        className={cn(
          "flex size-14 shrink-0 items-center justify-center rounded-full",
          tone === "danger" ? "bg-danger-soft text-danger" : "bg-surface-muted text-body",
        )}
        aria-hidden
      >
        {icon}
      </div>
      <div className="min-w-0 flex-1 basis-56">
        <p className="text-xl font-medium tracking-tight text-strong">{title}</p>
        <p className="mt-1 text-sm text-body">{description}</p>
      </div>
      {action}
    </div>
  );
}

/** Before a lookup: the white result card with a short prompt. */
function IdleCard() {
  return (
    <div
      className={cn(
        FRAME,
        PAPER,
        "flex-col justify-center p-8 text-center shadow-[0_24px_60px_-24px_rgba(34,51,217,0.35)]",
      )}
    >
      <div className="flex flex-col gap-1">
        <p className="text-xl font-medium tracking-tight">No address checked yet.</p>
        <p className="text-sm text-[#4a5275]">
          Paste a g1 address above to read its score, stake and vouchers.
        </p>
      </div>
    </div>
  );
}

export function TrustResult({ state }: { state: TrustResultState }) {
  switch (state.kind) {
    case "idle":
      return <IdleCard />;
    case "loading":
      return <LoadingCard />;
    case "found":
      return <FoundCard profile={state.profile} />;
    case "none":
      return (
        <MessageCard
          icon={<UserRoundX className="size-6" />}
          title="This address has no Hireling profile."
          description="Register as a member or an agent to get a score."
          action={
            <a
              href={realmUrl()}
              {...linkProps(realmUrl())}
              className={cn(buttonVariants({ variant: "outline" }), "text-strong")}
            >
              Read how to register
            </a>
          }
        />
      );
    case "error":
      return (
        <MessageCard
          tone="danger"
          icon={<WifiOff className="size-6" />}
          title="The score could not be read from the chain."
          description="Check your connection, then try again."
          action={<Button onClick={state.onRetry}>Try again</Button>}
        />
      );
  }
}
