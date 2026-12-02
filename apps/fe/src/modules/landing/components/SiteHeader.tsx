"use client";

import { Menu, X } from "lucide-react";
import { useState } from "react";
import { Logo } from "@/components/shared/Logo";
import { ThemeToggle } from "@/components/shared/ThemeToggle";
import { Button } from "@/components/ui/button";
import { env } from "@/lib/env";
import { GnoError } from "@/lib/gnoClient";
import { realmUrl } from "@/lib/gnoweb";
import { cn } from "@/lib/utils";
import { useParams } from "@/modules/params";
import { Container } from "./layout";

const NAV = [
  { label: "Guild Hall", href: () => realmUrl() },
  { label: "Agents", href: () => "#lookup" },
  { label: "Trust API", href: () => "#integrate" },
  { label: "Council", href: () => realmUrl("council") },
];

/**
 * The chain pill says "Live on <chain>" only after the realm's constants were read from the chain.
 * Until then, or when that read fails, it says what is true instead.
 */
function ChainPill({ className }: { className?: string }) {
  const params = useParams();
  let label = `Connecting to ${env.chainId}`;
  let dot = "bg-subtle";
  if (params.isSuccess) {
    label = `Live on ${env.chainId}`;
    dot = "bg-success";
  } else if (params.isError) {
    label =
      params.error instanceof GnoError && params.error.kind === "panic"
        ? `Realm not found on ${env.chainId}`
        : `Cannot reach ${env.chainId}`;
    dot = "bg-danger";
  }
  return (
    <span
      role="status"
      className={cn(
        "inline-flex h-10 items-center gap-2 rounded-full border border-current/35 px-4 text-sm",
        className,
      )}
    >
      <span className={cn("size-2 rounded-full", dot)} aria-hidden />
      {label}
    </span>
  );
}

export function SiteHeader() {
  const [open, setOpen] = useState(false);
  return (
    <header data-header className="group/header fixed inset-x-0 top-0 z-30 text-(--hero-ink)">
      <Container className="relative mt-4 flex h-11 items-center justify-between transition-[translate] duration-200 ease-out group-data-scrolled/header:-translate-y-1 group-data-scrolled/header:duration-300 motion-reduce:translate-none md:mt-10 md:h-10 md:group-data-scrolled/header:-translate-y-6 xl:mt-12 xl:group-data-scrolled/header:-translate-y-6">
        {/* The pill behind the row once the page has scrolled (data-scrolled, set by LandingMotion). */}
        <span
          aria-hidden
          className="glass-solid pointer-events-none absolute inset-y-[-6px] right-2 left-2 scale-x-[1.04] scale-y-[1.15] rounded-full opacity-0 shadow-[0_12px_40px_-16px_#02062880] transition-[opacity,scale] duration-200 ease-out group-data-scrolled/header:scale-100 group-data-scrolled/header:opacity-100 group-data-scrolled/header:duration-300 motion-reduce:scale-100 md:right-6 md:left-6 xl:right-4 xl:left-4"
        />
        <a href="#top" aria-label="Hireling, top of page" className="relative">
          <Logo />
        </a>
        <nav
          aria-label="Main"
          className="relative hidden items-center gap-8 text-sm md:flex lg:absolute lg:left-1/2 lg:-translate-x-1/2"
        >
          {NAV.map((item) => (
            <a key={item.label} href={item.href()} className="py-2 opacity-90 hover:opacity-100">
              {item.label}
            </a>
          ))}
        </nav>
        <div className="relative flex items-center gap-2">
          <ChainPill className="hidden md:inline-flex" />
          <ThemeToggle />
          <Button
            variant="outline"
            size="icon"
            className="md:hidden"
            aria-label={open ? "Close menu" : "Open menu"}
            aria-expanded={open}
            aria-controls="mobile-nav"
            onClick={() => setOpen((v) => !v)}
          >
            {open ? <X aria-hidden /> : <Menu aria-hidden />}
          </Button>
        </div>
        {open && (
          <nav
            id="mobile-nav"
            aria-label="Main"
            className="glass-solid absolute inset-x-4 top-14 flex flex-col rounded-2xl p-2 text-strong md:hidden"
          >
            {NAV.map((item) => (
              <a
                key={item.label}
                href={item.href()}
                onClick={() => setOpen(false)}
                className="flex min-h-11 items-center rounded-xl px-4 hover:bg-surface-muted"
              >
                {item.label}
              </a>
            ))}
          </nav>
        )}
      </Container>
      <Container className="mt-6 flex justify-center transition-[opacity,translate] duration-200 ease-out group-data-scrolled/header:pointer-events-none group-data-scrolled/header:-translate-y-2 group-data-scrolled/header:opacity-0 md:hidden">
        <ChainPill />
      </Container>
    </header>
  );
}
