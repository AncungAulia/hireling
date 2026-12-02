import { describe, expect, it } from "vitest";
import { agentUrl, realmUrl, tavernboardUrl } from "./gnoweb";

// vitest.config.mts sets the realm to gno.land/r/g1test/hireling/v1.
describe("gnoweb links", () => {
  it("builds the Guild Hall and agent pages from env", () => {
    expect(realmUrl()).toBe("https://latest.testnets.gno.land/r/g1test/hireling/v1");
    expect(realmUrl("council")).toBe(
      "https://latest.testnets.gno.land/r/g1test/hireling/v1:council",
    );
    expect(agentUrl("g1abc")).toBe(
      "https://latest.testnets.gno.land/r/g1test/hireling/v1:agent/g1abc",
    );
  });

  it("points the board example at the tavernboard realm of the same version", () => {
    expect(tavernboardUrl()).toBe("https://latest.testnets.gno.land/r/g1test/tavernboard/v1");
  });
});
