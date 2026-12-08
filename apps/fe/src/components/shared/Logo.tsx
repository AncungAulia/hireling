import { cn } from "@/lib/utils";

/** The Hireling mark (design/logo/hireling-mark.svg): two coins joined by one band. */
export function LogoMark({ className }: { className?: string }) {
  return (
    <svg viewBox="0 0 120 120" className={cn("size-6", className)} fill="currentColor" aria-hidden>
      <path d="M0 105V75A30 30 0 0 1 30 45H86A4 4 0 0 0 90 41V15A15 15 0 0 1 120 15V45A30 30 0 0 1 90 75H34A4 4 0 0 0 30 79V105A15 15 0 0 1 0 105Z" />
      <circle cx="15" cy="15" r="15" />
      <circle cx="105" cy="105" r="15" />
    </svg>
  );
}

export function Logo({ className }: { className?: string }) {
  return (
    <span className={cn("inline-flex items-center gap-2 text-lg font-medium", className)}>
      <LogoMark />
      Hireling
    </span>
  );
}
