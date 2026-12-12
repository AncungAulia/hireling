import { Suspense } from "react";
import { env } from "@/lib/env";
import { TrustLookup } from "@/modules/profiles";
import { Container, SectionTitle, SectionFlutes } from "./layout";

export function CheckScore() {
  return (
    <section
      id="lookup"
      // Fills the screen under the header (88 px, the in-page link offset), so the result card
      // reaches the bottom instead of leaving empty space.
      className="relative isolate flex min-h-[calc(100svh-88px)] flex-col pt-10 pb-12 md:pt-14 md:pb-16"
    >
      <SectionFlutes />
      <Container className="flex flex-1 flex-col">
        <div className="flex flex-1 flex-col gap-8">
          <SectionTitle title="Check a trust score.">
            Paste any g1 address. The score is read from the chain, nothing is cached.
          </SectionTitle>
          <div data-reveal className="flex flex-1 flex-col">
            <Suspense fallback={<div className="min-h-72" aria-hidden />}>
              <TrustLookup demoAgent={env.demoAgent} />
            </Suspense>
          </div>
        </div>
      </Container>
    </section>
  );
}
