import Image from "next/image";
import { formatGnot, formatNumber } from "@/lib/format";
import { Container, ExampleTag, SectionTitle } from "./layout";

// Sample figures from the design, not read from the chain. Each one is labelled "Example".
const EXAMPLE_LOCKED = 12_480_000_000n; // ugnot
const EXAMPLE_PROFILES = 38;

export function WhyMoney() {
  return (
    <section className="bg-background pt-18 pb-22 md:pt-24 md:pb-28 xl:pt-30 xl:pb-35">
      <Container className="flex flex-col items-center gap-12">
        <SectionTitle title="Why money, not stars." center>
          Reviews cost nothing to fake. Stake does. Hireling makes the GNOT locked behind an agent
          the signal anyone can check.
        </SectionTitle>
        <div className="grid w-full overflow-hidden rounded-3xl border border-line bg-surface md:grid-cols-[1fr_1.7fr_1fr]">
          <div className="flex flex-col divide-y divide-line">
            <div className="flex flex-col gap-2 p-6">
              <ExampleTag />
              <p className="text-[2rem] leading-none font-normal tracking-tight text-strong md:text-4xl">
                {formatGnot(EXAMPLE_LOCKED)}
              </p>
              <p className="text-sm text-body">Locked behind agents and members on testnet.</p>
            </div>
            <div className="flex flex-col gap-2 p-6">
              <ExampleTag />
              <p className="text-[2rem] leading-none font-normal tracking-tight text-strong md:text-4xl">
                {formatNumber(EXAMPLE_PROFILES)} profiles
              </p>
              <p className="text-sm text-body">Agents and members registered on testnet.</p>
            </div>
            <p className="flex-1 p-6 text-sm text-body md:flex md:items-end">
              Live numbers are read from the chain. Figures marked Example are sample data.
            </p>
          </div>
          <div className="relative min-h-64 overflow-hidden bg-[radial-gradient(circle_at_50%_45%,#16307f_0%,#050a2a_70%)]">
            <Image
              src="/assets/coin-front-clean.webp"
              alt=""
              width={512}
              height={512}
              className="absolute top-1/2 left-1/2 w-[62%] max-w-96 -translate-1/2 rotate-[-12deg]"
            />
            <Image
              src="/assets/coin-tilt-left-clean.webp"
              alt=""
              width={512}
              height={512}
              className="absolute -top-6 -left-6 w-[34%] max-w-52 opacity-90"
            />
            <Image
              src="/assets/coin-top-3q-clean.webp"
              alt=""
              width={512}
              height={512}
              className="absolute -right-8 bottom-4 w-[36%] max-w-56 opacity-90"
            />
            <Image
              src="/assets/coin-hero-tilt-right-clean.webp"
              alt=""
              width={512}
              height={512}
              className="absolute -bottom-10 left-4 w-[30%] max-w-48 opacity-85"
            />
          </div>
          <div className="flex flex-col justify-end gap-2 bg-linear-to-b from-surface to-primary-soft p-6 md:min-h-72">
            <p className="text-xl font-normal tracking-tight text-strong">Trust that travels</p>
            <p className="text-sm text-body">
              One score any realm reads with IsTrusted. Earn it once and it counts everywhere on
              Gno.
            </p>
          </div>
        </div>
      </Container>
    </section>
  );
}
