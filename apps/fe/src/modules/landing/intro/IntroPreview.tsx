"use client";

import { useCallback, useState } from "react";
import { Button } from "@/components/ui/button";
import { cn } from "@/lib/utils";
import { Landing } from "../components/Landing";
import { Intro, type IntroEnding, type IntroVariant } from "./Intro";

const VARIANTS: { id: IntroVariant; label: string }[] = [
  { id: "coins", label: "A · Two coins" },
  { id: "morph", label: "B · Morph" },
  { id: "draw", label: "C · Draw" },
];

const ENDINGS: { id: IntroEnding; label: string }[] = [
  { id: "fade", label: "Fade" },
  { id: "zoom", label: "Zoom" },
  { id: "flutes", label: "Flutes" },
];

/** The landing with an intro on top and a dock to switch between the intro variants and replay. */
export function IntroPreview() {
  const [variant, setVariant] = useState<IntroVariant>("morph");
  const [ending, setEnding] = useState<IntroEnding>("fade");
  const [run, setRun] = useState(0);
  const [playing, setPlaying] = useState(true);
  const done = useCallback(() => setPlaying(false), []);

  const play = (next: IntroVariant, nextEnding: IntroEnding = ending) => {
    window.scrollTo(0, 0);
    setVariant(next);
    setEnding(nextEnding);
    setPlaying(true);
    setRun((n) => n + 1);
  };

  return (
    <>
      <div key={run} className="contents">
        {playing && <Intro variant={variant} ending={ending} onDone={done} />}
        <Landing />
      </div>
      <nav
        aria-label="Intro variants"
        className="glass-solid fixed bottom-4 left-1/2 z-70 flex -translate-x-1/2 flex-col items-center gap-1 rounded-3xl p-1.5 shadow-[0_12px_40px_-12px_#02062899]"
      >
        <div className="flex items-center gap-1">
          <span className="w-10 px-2 text-xs text-subtle">Intro</span>
          {VARIANTS.map((v) => (
            <Button
              key={v.id}
              size="sm"
              variant={v.id === variant ? "default" : "ghost"}
              aria-pressed={v.id === variant}
              className={cn("rounded-full", v.id !== variant && "text-strong")}
              onClick={() => play(v.id)}
            >
              {v.label}
            </Button>
          ))}
        </div>
        <div className="flex items-center gap-1">
          <span className="w-10 px-2 text-xs text-subtle">Exit</span>
          {ENDINGS.map((e) => (
            <Button
              key={e.id}
              size="sm"
              variant={e.id === ending ? "default" : "ghost"}
              aria-pressed={e.id === ending}
              className={cn("rounded-full", e.id !== ending && "text-strong")}
              onClick={() => play(variant, e.id)}
            >
              {e.label}
            </Button>
          ))}
          <Button
            size="sm"
            variant="outline"
            className="rounded-full text-strong"
            onClick={() => play(variant)}
          >
            Replay
          </Button>
        </div>
      </nav>
    </>
  );
}
