"use client";

import { Moon, Sun } from "lucide-react";
import { useTheme } from "next-themes";
import type { MouseEvent } from "react";
import { Button } from "@/components/ui/button";
import { ribWipe } from "@/lib/motion";
import { cn } from "@/lib/utils";

/** How long the new theme takes to fill the glass ribs. */
const WIPE_MS = 900;
const FRAMES = 48;

/**
 * Switches between dark (default) and light. Both icons are in the markup and CSS shows the right
 * one from data-theme, so the server and the first browser render match.
 *
 * Where the browser has View Transitions, motion is allowed and the pointer is fine, the new theme
 * fills the screen rib by rib (the same 16.36 px ribs as the flutes), starting at the button.
 * Otherwise it switches at once: on a touch screen the page snapshot and the clip-path wipe took
 * about a second (#132).
 */
export function ThemeToggle({ className }: { className?: string }) {
  const { resolvedTheme, setTheme } = useTheme();

  const toggle = (event: MouseEvent<HTMLButtonElement>) => {
    const next = resolvedTheme === "light" ? "dark" : "light";
    const root = document.documentElement;
    if (
      typeof document.startViewTransition !== "function" ||
      matchMedia("(prefers-reduced-motion: reduce)").matches ||
      matchMedia("(pointer: coarse)").matches
    ) {
      setTheme(next);
      return;
    }
    const box = event.currentTarget.getBoundingClientRect();
    const originX = box.left + box.width / 2;
    const transition = document.startViewTransition(() => {
      // Set the attribute here, so the new snapshot already has the new theme.
      root.dataset.theme = next;
      root.style.colorScheme = next;
      setTheme(next);
    });
    transition.ready
      .then(() => {
        const width = root.clientWidth;
        const height = window.innerHeight;
        const frames = Array.from({ length: FRAMES + 1 }, (_, k) => ({
          clipPath: ribWipe(width, height, originX, k / FRAMES),
        }));
        root.animate(frames, {
          duration: WIPE_MS,
          easing: "linear",
          pseudoElement: "::view-transition-new(root)",
        });
      })
      .catch(() => {
        // The transition was skipped; the theme has still changed.
      });
  };

  return (
    <Button
      variant="outline"
      size="icon"
      className={cn(className)}
      aria-label="Switch between dark and light theme"
      onClick={toggle}
    >
      <Sun className="light:hidden" aria-hidden />
      <Moon className="hidden light:block" aria-hidden />
    </Button>
  );
}
