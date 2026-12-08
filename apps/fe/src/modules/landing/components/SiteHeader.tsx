"use client";

import { Menu, X } from "lucide-react";
import { useState } from "react";
import { Logo } from "@/components/shared/Logo";
import { ThemeToggle } from "@/components/shared/ThemeToggle";
import { Button } from "@/components/ui/button";
import { env } from "@/lib/env";
import { GnoError } from "@/lib/gnoClient";
import { realmUrl } from "@/lib/gnoweb";
import { cn, linkProps } from "@/lib/utils";
import { useParams } from "@/modules/params";
import { Container } from "./layout";

// Once the header is a pill, the controls inside it drop their own outline and tint, so they read
// as part of the pill instead of pills within a pill.
const IN_PILL =
  "transition-[transform,background-color,border-color] duration-300 ease-out group-data-scrolled/header:border-transparent group-data-scrolled/header:bg-transparent group-data-scrolled/header:backdrop-blur-none";

// Section links are in-page on the landing; elsewhere (the 404 page) they go to "/#section", and
// the boot script in the root layout scrolls there after load.
const NAV = [
  { label: "Guild Hall", href: () => realmUrl() },
  { label: "Agents", href: (home: string) => `${home}#lookup` },
  { label: "Trust API", href: (home: string) => `${home}#integrate` },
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
        "inline-flex h-10 items-center gap-2 rounded-full border border-current/35 bg-current/5 px-4 text-sm backdrop-blur-md",
        className,
      )}
    >
      <span className={cn("size-2 rounded-full", dot)} aria-hidden />
      {label}
    </span>
  );
}

/** The landing header. `onLanding` false (the 404 page) points the logo and section links to /. */
export function SiteHeader({ onLanding = true }: { onLanding?: boolean }) {
  const [open, setOpen] = useState(false);
  const home = onLanding ? "" : "/";
  return (
    <header data-header className="group/header fixed inset-x-0 top-0 z-30 text-(--hero-ink)">
      {/* Glass behind the row once the page has scrolled (data-scrolled, set by LandingMotion): it
          appears as wide as the screen and narrows into a pill (.nav-pill in globals.css). */}
      <span aria-hidden className="nav-pill">
        <span className="nav-pill-ring" />
      </span>
      <Container className="relative mt-4 flex h-11 items-center justify-between md:mt-10 md:h-10 xl:mt-12">
        <a
          href={onLanding ? "#top" : "/"}
          aria-label={onLanding ? "Hireling, top of page" : "Hireling home"}
          className="relative"
        >
          <Logo />
        </a>
        <nav
          aria-label="Main"
          className="relative hidden items-center gap-8 text-sm md:flex lg:absolute lg:left-1/2 lg:-translate-x-1/2"
        >
          {NAV.map((item) => (
            <a
              key={item.label}
              href={item.href(home)}
              {...linkProps(item.href(home))}
              className="py-2 opacity-90 hover:opacity-100"
            >
              {item.label}
            </a>
          ))}
        </nav>
        <div className="relative flex items-center gap-2">
          <ChainPill className={cn("hidden md:inline-flex", IN_PILL)} />
          <ThemeToggle className={IN_PILL} />
          <Button
            variant="outline"
            size="icon"
            className={cn("md:hidden", IN_PILL)}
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
            className="glass-solid absolute inset-x-4 top-14 z-10 flex flex-col rounded-2xl p-2 text-strong md:hidden"
          >
            {NAV.map((item) => (
              <a
                key={item.label}
                href={item.href(home)}
                {...linkProps(item.href(home))}
                onClick={() => setOpen(false)}
                className="flex min-h-11 items-center rounded-xl px-4 hover:bg-surface-muted"
              >
                {item.label}
              </a>
            ))}
            {/* The chain status moves in here while the menu is open (the pill below the header
                would sit on top of the menu). */}
            <ChainPill className="m-2 self-start" />
          </nav>
        )}
      </Container>
      <Container
        className={cn(
          "mt-6 flex justify-center transition-opacity duration-200 ease-out group-data-scrolled/header:pointer-events-none group-data-scrolled/header:opacity-0 md:hidden",
          open && "hidden",
        )}
      >
        <ChainPill />
      </Container>
    </header>
  );
}
