import { ArrowRight } from "lucide-react";
import Image from "next/image";
import { LogoMark } from "@/components/shared/Logo";
import { buttonVariants } from "@/components/ui/button";
import { cn } from "@/lib/utils";
import { HeroBackdrop } from "./Hero";
import { Container } from "./layout";
import { SiteHeader } from "./SiteHeader";

/**
 * The 404 page (design: the "404 ·" frames in design/hireling.pen). It is the landing hero without
 * the cards: the same glows, flutes and horizon arc, a coin, one line and one way back home.
 */
export function NotFound() {
  return (
    <>
      <SiteHeader onLanding={false} />
      <main className="flex flex-1 flex-col">
        <section className="relative isolate flex min-h-svh flex-col overflow-hidden bg-(--hero-base) text-(--hero-ink)">
          <HeroBackdrop />
          <div
            className="pointer-events-none absolute top-[640px] left-[calc(50%-295px)] h-[300px] w-[590px] rounded-[50%] border border-current/20 md:top-[640px] md:left-[calc(50%-457px)] md:h-[380px] md:w-[914px] xl:top-[660px] xl:left-[calc(50%-800px)] xl:h-[560px] xl:w-[1600px]"
            aria-hidden
          />
          <Container className="relative z-20 flex flex-1 flex-col items-center justify-center pt-28 pb-24 text-center">
            {/* The design's "Glass Coin front": the plain coin render with the mark on its face. */}
            <div className="relative -my-8 size-50">
              <Image
                src="/assets/coin-front-smooth.webp"
                alt=""
                width={400}
                height={400}
                priority
                className="size-full drop-shadow-[0_24px_40px_rgba(2,6,40,0.45)]"
              />
              <LogoMark className="absolute top-1/2 left-[47.5%] size-[28%] -translate-1/2 text-[#d6ecfa] opacity-85" />
            </div>
            <p className="mt-10 text-sm font-medium tracking-[0.2em] text-(--hero-ink-muted)">
              ERROR 404
            </p>
            <h1 className="mt-5 text-[2.75rem] leading-[1.06] font-normal tracking-[-1.1px] md:text-[4rem] md:tracking-[-1.7px] xl:text-[5.5rem] xl:leading-[1.08] xl:tracking-[-2.5px]">
              Nothing is staked
              <br />
              at this address.
            </h1>
            <p className="mt-5 text-[1.0625rem] leading-[1.5] text-(--hero-ink-muted) md:text-xl">
              This page does not exist, or it has moved.
            </p>
            {/* A full page load on purpose: the boot script runs again, so the landing starts at the top
                with its intro. */}
            {/* eslint-disable-next-line @next/next/no-html-link-for-pages */}
            <a href="/" className={cn(buttonVariants({ size: "lg" }), "mt-7 w-full md:w-auto")}>
              Back to Hireling
              <ArrowRight aria-hidden />
            </a>
          </Container>
          <div
            className="fade-to-bg pointer-events-none absolute inset-x-0 bottom-0 z-10 h-40 md:h-56"
            aria-hidden
          />
        </section>
      </main>
    </>
  );
}
