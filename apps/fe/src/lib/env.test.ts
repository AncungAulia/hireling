import { describe, expect, it } from "vitest";
import { parseEnv } from "./env";

const GOOD = {
  NEXT_PUBLIC_GNO_RPC_URL: "https://rpc.onyx.testnets.gno.land:443",
  NEXT_PUBLIC_GNO_CHAIN_ID: "onyx-1",
  NEXT_PUBLIC_HIRELING_REALM: "gno.land/r/g1x/hireling",
  NEXT_PUBLIC_GNOWEB_URL: "https://latest.testnets.gno.land/",
};

describe("parseEnv", () => {
  it("throws when the RPC URL is missing", () => {
    expect(() => parseEnv({ ...GOOD, NEXT_PUBLIC_GNO_RPC_URL: undefined })).toThrow();
  });

  it("throws when the realm path is malformed", () => {
    expect(() => parseEnv({ ...GOOD, NEXT_PUBLIC_HIRELING_REALM: "hireling" })).toThrow();
  });

  it("derives the package path from the realm path", () => {
    const env = parseEnv(GOOD);
    expect(env.realmPath).toBe("gno.land/r/g1x/hireling");
    expect(env.pkgPath).toBe("gno.land/p/g1x/hireling");
    expect(env.rpcUrl).toBe(GOOD.NEXT_PUBLIC_GNO_RPC_URL);
    expect(env.chainId).toBe("onyx-1");
    expect(env.gnowebUrl).toBe("https://latest.testnets.gno.land");
  });

  it("keeps a version suffix", () => {
    const env = parseEnv({ ...GOOD, NEXT_PUBLIC_HIRELING_REALM: "gno.land/r/g1x/hireling/v1" });
    expect(env.pkgPath).toBe("gno.land/p/g1x/hireling/v1");
  });

  it("the demo agent is optional: empty or unset means none", () => {
    expect(parseEnv(GOOD).demoAgent).toBeNull();
    expect(parseEnv({ ...GOOD, NEXT_PUBLIC_DEMO_AGENT: " " }).demoAgent).toBeNull();
  });

  it("reads a demo agent address and rejects a malformed one", () => {
    const addr = "g1qtfq3uvnahh7rdrv02zemqv6m8rmcvcr40kh65";
    expect(parseEnv({ ...GOOD, NEXT_PUBLIC_DEMO_AGENT: ` ${addr} ` }).demoAgent).toBe(addr);
    expect(() => parseEnv({ ...GOOD, NEXT_PUBLIC_DEMO_AGENT: "g1nope" })).toThrow();
  });
});
