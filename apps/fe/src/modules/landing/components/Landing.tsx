import { Intro } from "../intro/Intro";
import { LandingMotion } from "../motion/LandingMotion";
import { CheckScore } from "./CheckScore";
import { Collateral } from "./Collateral";
import { FollowOneHire } from "./FollowOneHire";
import { Hero } from "./Hero";
import { HonestNotes } from "./HonestNotes";
import { IntegrateSnippet } from "./IntegrateSnippet";
import { ScoreFormula } from "./ScoreFormula";
import { ScrollIndicator } from "./ScrollIndicator";
import { SiteFooter } from "./SiteFooter";
import { SiteHeader } from "./SiteHeader";
import { TrustTravels } from "./TrustTravels";
import { WhyMoney } from "./WhyMoney";

export function Landing() {
  return (
    <>
      <Intro />
      <SiteHeader />
      <main className="flex flex-1 flex-col">
        <Hero />
        <WhyMoney />
        <div>
          <Collateral />
          <TrustTravels />
          <FollowOneHire />
          <ScoreFormula />
          {/* #138: the why and the how come first, then one line for realms and a live score. */}
          <IntegrateSnippet />
          <CheckScore />
          <HonestNotes />
        </div>
      </main>
      <SiteFooter />
      <LandingMotion />
      <ScrollIndicator />
    </>
  );
}
