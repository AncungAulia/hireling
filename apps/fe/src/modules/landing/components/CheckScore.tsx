import { Suspense } from "react";
import { TrustLookup } from "@/modules/profiles";
import { Container, SectionTitle, SectionFlutes } from "./layout";

export function CheckScore() {
  return (
    <section id="lookup" className="relative isolate py-18 md:py-24 xl:py-28">
      <SectionFlutes />
      <Container>
        <div className="flex flex-col gap-8 xl:max-w-[63rem]">
          <SectionTitle title="Check a trust score.">
            Paste any g1 address. The score is read from the chain, nothing is cached.
          </SectionTitle>
          <div data-reveal>
            <Suspense fallback={<div className="min-h-72" aria-hidden />}>
              <TrustLookup />
            </Suspense>
          </div>
        </div>
      </Container>
    </section>
  );
}
