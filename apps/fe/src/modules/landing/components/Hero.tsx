import Image from "next/image";
import { buttonVariants } from "@/components/ui/button";
import { realmUrl } from "@/lib/gnoweb";
import { cn, linkProps } from "@/lib/utils";
import { Container, MaskWords } from "./layout";
import { FluteField } from "./FluteField";

// The fan of cards is art from the Hero Cards frame. The numbers in it are sample data.
// Each card copies its frame in Landing · Mobile 390 / Tablet 834 / Desktop 1440: --x is the
// left edge from the centre line, --y the top edge from the top of the hero, --w the width and
// --r the tilt. pen.dev turns a card around its top-left corner, so the transform origin is too.
// On a phone only three cards show (score, graph, agent), fanned evenly; five did not fit 390 px.
const CARDS = [
  {
    src: "/assets/cards/hero-stake.webp",
    alt: "Example card: 100 GNOT self-stake, locked on chain",
    pos: "z-1 hidden [--r:-22deg] md:block md:[--x:-419px] md:[--y:741px] md:[--w:170px] xl:[--x:-621px] xl:[--y:913px] xl:[--w:230px]",
  },
  {
    src: "/assets/cards/hero-score.webp",
    alt: "Example card: trust score 240, plus 20% diversity",
    pos: "z-2 [--x:-192px] [--y:684px] [--w:150px] [--r:-12deg] md:[--x:-259px] md:[--y:675px] md:[--w:170px] md:[--r:-11deg] xl:[--x:-376px] xl:[--y:822px] xl:[--w:230px]",
  },
  {
    src: "/assets/cards/hero-graph.webp",
    alt: "Example card: trust graph with 3 vouchers and 1 warming up",
    pos: "z-5 [--x:-75px] [--y:656px] [--w:150px] [--r:0deg] md:z-3 md:[--x:-85px] md:[--y:641px] md:[--w:170px] xl:[--x:-115px] xl:[--y:773px] xl:[--w:230px]",
  },
  {
    src: "/assets/cards/hero-board.webp",
    alt: "Example card: top agents by trust score",
    pos: "z-3 hidden [--r:11deg] md:block md:z-4 md:[--x:92px] md:[--y:643px] md:[--w:170px] xl:[--x:150px] xl:[--y:778px] xl:[--w:230px]",
  },
  {
    src: "/assets/cards/hero-agent.webp",
    alt: "Example card: your agent, active, trust score 240",
    pos: "z-4 [--x:48px] [--y:653px] [--w:150px] [--r:12deg] md:z-5 md:[--x:261px] md:[--y:677px] md:[--w:170px] md:[--r:22deg] xl:[--x:408px] xl:[--y:826px] xl:[--w:230px]",
  },
];

// The glow ellipses of the Hero frame, drawn under the flutes. Same numbers as the cards: --x from
// the centre line, --y from the top, --r turns around the top-left corner. Colours are per theme in
// globals.css (--hb-*).
const GLOWS = [
  "[background:var(--hb-wedge)] blur-[80px] [--x:-715px] [--y:-200px] [--w:900px] [--h:1100px] md:[--x:-1117px] md:[--y:-220px] md:[--w:1300px] md:[--h:1300px] xl:[--x:-1480px] xl:[--y:-260px] xl:[--w:1560px] xl:[--h:1560px]",
  "[background:var(--hb-field)] blur-[80px] [--x:-300px] [--y:-140px] [--w:600px] [--h:800px] md:[--x:-450px] md:[--y:-160px] md:[--w:900px] md:[--h:1100px] xl:[--x:-600px] xl:[--y:-160px] xl:[--w:1200px] xl:[--h:1300px]",
  "[background:var(--hb-lower)] blur-[80px] [--x:-225px] [--y:500px] [--w:450px] [--h:320px] md:[--x:-310px] md:[--y:560px] md:[--w:620px] md:[--h:420px] xl:[--x:-450px] xl:[--y:700px] xl:[--w:900px] xl:[--h:520px]",
  "[background:var(--hb-band)] opacity-70 blur-[70px] [--r:-32deg] [--x:-350px] [--y:300px] [--w:700px] [--h:300px] md:[--x:-550px] md:[--y:360px] md:[--w:1100px] md:[--h:380px] xl:[--x:-800px] xl:[--y:380px] xl:[--w:1600px] xl:[--h:460px]",
  "[background:var(--hb-glow)] opacity-28 blur-[70px] [--x:-350px] [--y:-380px] [--w:700px] [--h:700px] md:[--x:-450px] md:[--y:-420px] md:[--w:900px] md:[--h:900px] xl:[--x:-650px] xl:[--y:-440px] xl:[--w:1300px] xl:[--h:1100px]",
  "[background:var(--hb-core)] opacity-(--hb-core-op) blur-[50px] [--x:25px] [--y:-100px] [--w:300px] [--h:280px] md:[--x:103px] md:[--y:-120px] md:[--w:380px] md:[--h:360px] xl:[--x:-260px] xl:[--y:60px] xl:[--w:520px] xl:[--h:480px]",
  "[background:var(--hb-diag)] blur-[50px] [--r:-32deg] [--x:-350px] [--y:200px] [--w:700px] [--h:160px] md:[--x:-500px] md:[--y:200px] md:[--w:1000px] md:[--h:200px] xl:[--x:-610px] xl:[--y:200px] xl:[--w:1300px] xl:[--h:220px]",
];

/** The hero's glows and flutes, shared with the 404 page. */
export function HeroBackdrop() {
  return (
    <div className="pointer-events-none absolute inset-0" aria-hidden>
      {GLOWS.map((glow) => (
        <div
          key={glow}
          className={cn(
            "absolute top-(--y) left-[calc(50%+var(--x))] h-(--h) w-(--w) origin-top-left rotate-(--r) rounded-[50%]",
            glow,
          )}
        />
      ))}
      <FluteField />
    </div>
  );
}

export function Hero() {
  return (
    <section
      id="top"
      data-hero
      className="relative h-[960px] overflow-hidden bg-(--hero-base) text-(--hero-ink) md:h-[948px] xl:h-[1228px]"
    >
      <HeroBackdrop />
      <Container className="relative z-10 flex flex-col items-center pt-[156px] text-center md:pt-[150px] xl:pt-[176px]">
        <h1 className="text-[2.75rem] leading-[1.06] font-normal tracking-[-1.1px] md:text-[4rem] md:tracking-[-1.7px] xl:text-[5.5rem] xl:leading-[1.08] xl:tracking-[-2.5px]">
          <MaskWords
            lines={["Trust that has", "money behind it."]}
            breakClassName="hidden md:inline"
          />
        </h1>
        <p
          data-hero-in
          className="mt-5 max-w-[36rem] text-[1.0625rem] leading-[1.5] text-(--hero-ink-muted) md:mt-[26px] md:text-xl"
        >
          Any realm checks an address in one line.
          <br />
          The score is backed by locked GNOT that can be slashed.
        </p>
        {/* The one call the pitch is about (#98). Text, not a link: the snippet below is the example. */}
        <p
          data-hero-in
          className="mt-5 flex h-12 items-center rounded-xl bg-[#03050f] px-5 font-mono text-[0.9375rem] font-medium text-[#c7cef5] md:text-[1.0625rem] xl:mt-6 xl:text-lg"
        >
          <code>
            hireling.<span className="text-[#8fa2ff]">IsTrusted</span>(addr, min)
          </code>
        </p>
        <div
          data-hero-in
          className="mt-[26px] flex w-full flex-col gap-3 md:mt-7 md:w-auto md:flex-row xl:mt-8"
        >
          <a
            href={realmUrl()}
            {...linkProps(realmUrl())}
            className={cn(buttonVariants({ size: "lg" }))}
          >
            Vouch for an agent
          </a>
          <a
            href={realmUrl()}
            {...linkProps(realmUrl())}
            className={cn(buttonVariants({ variant: "outline", size: "lg" }))}
          >
            Open Hireling on gnoweb
          </a>
        </div>
      </Container>

      <div role="group" aria-label="Example cards from Hireling on gnoweb">
        <div
          className="pointer-events-none absolute top-[620px] left-[calc(50%-295px)] h-[300px] w-[590px] rounded-[50%] border border-current/20 md:top-[556px] md:left-[calc(50%-457px)] md:h-[380px] md:w-[914px] xl:top-[656px] xl:left-[calc(50%-800px)] xl:h-[560px] xl:w-[1600px]"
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
            data-hero-card
            className={cn(
              "absolute top-(--y) left-[calc(50%+var(--x))] w-(--w) max-w-none origin-top-left rotate-(--r) drop-shadow-[0_30px_40px_rgba(2,6,40,0.55)]",
              card.pos,
            )}
          />
        ))}
      </div>
      <div
        className="fade-to-bg pointer-events-none absolute inset-x-0 bottom-0 z-10 h-60 md:h-80 xl:h-[420px]"
        aria-hidden
      />
    </section>
  );
}
