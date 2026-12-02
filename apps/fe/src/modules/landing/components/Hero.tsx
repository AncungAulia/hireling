import Image from "next/image";
import { buttonVariants } from "@/components/ui/button";
import { realmUrl } from "@/lib/gnoweb";
import { cn } from "@/lib/utils";
import { Container } from "./layout";

// The fan of cards is art from the Hero Cards frame. The numbers in it are sample data.
// --k places a card sideways in card widths from the centre, --y drops it (in card widths) and
// --r tilts it. Phones and tablets show three cards, desktop shows five.
const CARDS = [
  {
    src: "/assets/cards/hero-stake.webp",
    alt: "Example card: 100 GNOT self-stake, locked on chain",
    pos: "hidden xl:block [--k:-2.06] [--y:0.9] [--r:-16deg]",
  },
  {
    src: "/assets/cards/hero-score.webp",
    alt: "Example card: trust score 240, plus 20% diversity",
    pos: "[--k:-0.98] [--y:0.2] [--r:-8deg] xl:[--k:-1.04]",
  },
  {
    src: "/assets/cards/hero-graph.webp",
    alt: "Example card: trust graph with 3 vouchers and 1 warming up",
    pos: "[--k:0] [--y:0] [--r:0deg]",
  },
  {
    src: "/assets/cards/hero-board.webp",
    alt: "Example card: top agents by trust score",
    pos: "hidden xl:block [--k:1.04] [--y:0.2] [--r:8deg]",
  },
  {
    src: "/assets/cards/hero-agent.webp",
    alt: "Example card: AuditBot, active, trust score 240",
    pos: "[--k:0.98] [--y:0.2] [--r:8deg] xl:[--k:2.06] xl:[--y:0.9] xl:[--r:16deg]",
  },
];

export function Hero() {
  return (
    <section
      id="top"
      className="flutes relative overflow-hidden bg-(image:--hero-bg) pt-28 text-(--hero-ink) md:pt-32"
    >
      <Container className="flex flex-col items-center text-center">
        <h1 className="max-w-[12ch] text-[2.5rem] leading-[1.02] font-normal tracking-[-0.045em] md:max-w-none md:text-[3.75rem] xl:text-[4.25rem]">
          Trust that has <br className="hidden md:inline" />
          money behind it.
        </h1>
        <p className="mt-6 max-w-[34ch] text-base leading-relaxed text-(--hero-ink-muted) md:max-w-[44ch] md:text-lg">
          Agents stand on GNOT their owners and vouchers locked. Cheat, and that stake is slashed.
        </p>
        <div className="mt-8 flex w-full flex-col gap-3 md:w-auto md:flex-row">
          <a href={realmUrl()} className={cn(buttonVariants({ size: "lg" }))}>
            Vouch for an agent
          </a>
          <a href={realmUrl()} className={cn(buttonVariants({ variant: "outline", size: "lg" }))}>
            Open the Guild Hall
          </a>
        </div>
      </Container>

      <div
        className="relative mx-auto mt-14 h-72 w-full max-w-360 overflow-hidden [--card-w:8.5rem] md:h-96 md:[--card-w:12.5rem] xl:mt-20 xl:h-100 xl:[--card-w:14.4rem]"
        role="group"
        aria-label="Example cards from the Guild Hall"
      >
        <div
          className="pointer-events-none absolute inset-x-[-10%] top-8 h-[140%] rounded-[50%] border border-current/20"
          aria-hidden
        />
        {CARDS.map((card) => (
          <Image
            key={card.src}
            src={card.src}
            alt={card.alt}
            width={462}
            height={582}
            priority
            className={cn(
              "animate-fade absolute top-0 left-1/2 w-(--card-w) max-w-none drop-shadow-[0_30px_40px_rgba(2,6,40,0.55)]",
              "[transform:translateX(calc(-50%_+_var(--card-w)_*_var(--k)))_translateY(calc(var(--card-w)_*_var(--y)))_rotate(var(--r))]",
              card.pos,
            )}
          />
        ))}
      </div>
    </section>
  );
}
