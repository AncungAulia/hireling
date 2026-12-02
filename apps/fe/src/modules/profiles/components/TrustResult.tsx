import { UserRoundX, WifiOff } from "lucide-react";
import { Button, buttonVariants } from "@/components/ui/button";
import { Skeleton } from "@/components/ui/skeleton";
import { formatAddress, formatGnot, formatNumber } from "@/lib/format";
import { agentUrl, realmUrl } from "@/lib/gnoweb";
import { cn, linkProps } from "@/lib/utils";
import type { Profile } from "../schemas/profile.schema";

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

const STATUS_STYLES: Record<Profile["status"], string> = {
  active: "bg-success-soft text-success",
  inactive: "bg-warning-soft text-warning",
  banned: "bg-danger-soft text-danger",
};

/** The stake split as a ring: self-stake and vouchers. Decorative, the numbers sit beside it. */
function ScoreRing({ score, self, vouched }: { score: number; self: bigint; vouched: bigint }) {
  const radius = 46;
  const circumference = 2 * Math.PI * radius;
  const total = self + vouched;
  const selfShare = total === 0n ? 0 : Number((self * 10000n) / total) / 10000;
  const selfLength = circumference * selfShare;
  const vouchedLength = circumference - selfLength;
  return (
    <div className="relative size-26 shrink-0">
      <svg viewBox="0 0 104 104" className="size-full -rotate-90" aria-hidden>
        <circle cx="52" cy="52" r={radius} fill="none" stroke="#dde2f7" strokeWidth="8" />
        {total > 0n && (
          <>
            <circle
              cx="52"
              cy="52"
              r={radius}
              fill="none"
              stroke="#15803d"
              strokeWidth="8"
              strokeDasharray={`${selfLength} ${circumference}`}
            />
            <circle
              cx="52"
              cy="52"
              r={radius}
              fill="none"
              stroke="#3d4ef5"
              strokeWidth="8"
              strokeDasharray={`${vouchedLength} ${circumference}`}
              strokeDashoffset={-selfLength}
            />
          </>
        )}
      </svg>
      <div className="absolute inset-0 flex flex-col items-center justify-center">
        <span className="text-[1.75rem] leading-none font-medium tracking-tight">{score}</span>
        <span className="mt-1 text-[0.6875rem] text-[#4a5275]">Trust score</span>
      </div>
    </div>
  );
}

function FoundCard({ profile }: { profile: Profile }) {
  const totalStake = profile.selfStake + profile.activeVouched;
  return (
    <div
      className={cn(
        FRAME,
        PAPER,
        "flex-wrap gap-x-8 gap-y-5 p-6 shadow-[0_24px_60px_-24px_rgba(34,51,217,0.55)]",
      )}
    >
      <ScoreRing score={profile.score} self={profile.selfStake} vouched={profile.activeVouched} />
      <div className="min-w-0 flex-1 basis-40">
        <p className="text-2xl font-medium tracking-tight break-words">{profile.name}</p>
        <p className="mt-1 font-mono text-xs text-[#4a5275]">{formatAddress(profile.addr)}</p>
        <span
          className={cn(
            "mt-3 inline-flex items-center gap-1.5 rounded-full px-3 py-1 text-sm font-medium",
            STATUS_STYLES[profile.status],
          )}
        >
          <span className="size-1.5 rounded-full bg-current" aria-hidden />
          {profile.status}
        </span>
      </div>
      <dl className="grid min-w-52 flex-1 basis-60 grid-cols-[1fr_auto] gap-x-6 gap-y-2 text-sm">
        <dt className="text-[#4a5275]">Total stake</dt>
        <dd className="text-right font-mono font-semibold">{formatGnot(totalStake)}</dd>
        <dt className="text-[#4a5275]">Vouchers counted</dt>
        <dd className="text-right font-mono font-semibold">
          {formatNumber(profile.diverseVouchers)}
        </dd>
        <dt className="text-[#4a5275]">Strikes</dt>
        <dd className="text-right font-mono font-semibold">{formatNumber(profile.strikes)}</dd>
      </dl>
      <a
        href={agentUrl(profile.addr)}
        {...linkProps(agentUrl(profile.addr))}
        className={cn(buttonVariants({ variant: "outline", size: "lg" }), "text-[#0b1033]")}
      >
        Open on gnoweb
      </a>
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

/** Before a lookup: the white result card with a faint outline of what a score will look like. */
function IdleCard() {
  return (
    <div
      className={cn(
        FRAME,
        PAPER,
        "flex-col justify-center gap-6 p-8 text-center shadow-[0_24px_60px_-24px_rgba(34,51,217,0.35)]",
      )}
    >
      <div aria-hidden className="flex items-center gap-6 opacity-70">
        <div className="relative size-26 shrink-0">
          <svg viewBox="0 0 104 104" className="size-full -rotate-90">
            <circle cx="52" cy="52" r="46" fill="none" stroke="#dde2f7" strokeWidth="8" />
            <circle
              cx="52"
              cy="52"
              r="46"
              fill="none"
              stroke="#b9c1ee"
              strokeWidth="8"
              strokeLinecap="round"
              strokeDasharray="70 220"
            />
          </svg>
          <span className="absolute inset-0 flex items-center justify-center font-mono text-2xl font-semibold text-[#9aa3cf]">
            ?
          </span>
        </div>
        <div className="hidden w-40 flex-col gap-2.5 sm:flex">
          <span className="h-2.5 w-full rounded-full bg-[#dde2f7]" />
          <span className="h-2.5 w-3/4 rounded-full bg-[#dde2f7]" />
          <span className="h-2.5 w-1/2 rounded-full bg-[#dde2f7]" />
        </div>
      </div>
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
      return (
        <div
          role="status"
          aria-label="Reading the chain"
          className={cn(FRAME, "glass-solid flex-wrap gap-6 p-6")}
        >
          <Skeleton className="size-26 shrink-0 rounded-full" />
          <div className="flex w-40 flex-col gap-2">
            <Skeleton className="h-4 w-full" />
            <Skeleton className="h-4 w-3/4" />
            <Skeleton className="h-4 w-1/2" />
          </div>
          <div className="flex min-w-40 flex-1 flex-col gap-2">
            <Skeleton className="h-4 w-full" />
            <Skeleton className="h-4 w-full" />
            <Skeleton className="h-4 w-full" />
          </div>
          <Skeleton className="h-12 w-40 rounded-full" />
        </div>
      );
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
