import { beforeEach, describe, expect, it, vi } from "vitest";
import { abciQuery, GnoError } from "@/lib/gnoClient";
import { getProfile } from "./profiles.api";

vi.mock("@/lib/gnoClient", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@/lib/gnoClient")>()),
  abciQuery: vi.fn(),
}));

const ADDR = "g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5";

/** What vm/qeval returns for a function that returns this Go string. */
const goString = (s: string) => `(${JSON.stringify(s)} string)`;

const PROFILE = {
  addr: ADDR,
  owner: "g1owner0000000000000000000000000000000000",
  kind: "agent",
  name: "AuditBot",
  desc: "Reviews Gno realms.",
  status: "active",
  selfStake: 10_000_000,
  lockedStake: 0,
  activeVouched: 30_000_000,
  diverseVouchers: 2,
  strikes: 0,
  score: 240,
  capacityLeft: 5_000_000,
};

// What a panic raised by the realm looks like is not captured on Onyx yet (ProfileJSON itself never
// panics in sc/r/hireling/v1), so this fixture is built by hand from the `hireling: ` prefix rule.
const REALM_PANIC = new GnoError("panic", "hireling: no such profile");
// Captured on Onyx: the realm path does not exist (v1 is not deployed).
const NO_PACKAGE = new GnoError("panic", "package not found: gno.land/r/g1x/hireling/v1");

const query = vi.mocked(abciQuery);

beforeEach(() => {
  query.mockReset();
});

describe("getProfile", () => {
  it("treats an empty string and {} as not registered", async () => {
    query.mockResolvedValueOnce('("" string)');
    expect(await getProfile(ADDR)).toBeNull();
    query.mockResolvedValueOnce('("{}" string)');
    expect(await getProfile(ADDR)).toBeNull();
  });

  it("treats a panic raised by the realm as not registered", async () => {
    query.mockRejectedValueOnce(REALM_PANIC);
    expect(await getProfile(ADDR)).toBeNull();
  });

  it("does not hide a missing realm as not registered", async () => {
    query.mockRejectedValueOnce(NO_PACKAGE);
    await expect(getProfile(ADDR)).rejects.toMatchObject({ kind: "panic" });
  });

  it("parses a full ProfileJSON into bigint stakes", async () => {
    query.mockResolvedValueOnce(goString(JSON.stringify(PROFILE)));
    const profile = await getProfile(ADDR);
    expect(profile?.name).toBe("AuditBot");
    expect(profile?.selfStake).toBe(10_000_000n);
    expect(profile?.activeVouched).toBe(30_000_000n);
    expect(profile?.capacityLeft).toBe(5_000_000n);
    expect(profile?.score).toBe(240);
    expect(query).toHaveBeenCalledWith(
      "vm/qeval",
      expect.stringContaining(`ProfileJSON("${ADDR}")`),
    );
  });

  it("keeps a name that looks like Markdown as plain text", async () => {
    const name = "[Approve](javascript:alert(1))";
    query.mockResolvedValueOnce(goString(JSON.stringify({ ...PROFILE, name })));
    expect((await getProfile(ADDR))?.name).toBe(name);
  });

  it("is an error when the network fails, not 'not registered'", async () => {
    query.mockRejectedValueOnce(new GnoError("network", "Failed to fetch"));
    await expect(getProfile(ADDR)).rejects.toMatchObject({ kind: "network" });
  });

  it("is a format error when the profile has the wrong shape", async () => {
    query.mockResolvedValueOnce(goString(JSON.stringify({ ...PROFILE, status: "pending" })));
    await expect(getProfile(ADDR)).rejects.toMatchObject({ kind: "format" });
    query.mockResolvedValueOnce("(42 int64)");
    await expect(getProfile(ADDR)).rejects.toMatchObject({ kind: "format" });
  });

  it("never puts a non-address into the expression", async () => {
    await expect(getProfile('g1x") + evil("')).rejects.toMatchObject({ kind: "format" });
    expect(query).not.toHaveBeenCalled();
  });
});
