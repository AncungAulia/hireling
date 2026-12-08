import { beforeEach, describe, expect, it, vi } from "vitest";
import { abciQuery } from "@/lib/gnoClient";
import { getParams } from "./params.api";

vi.mock("@/lib/gnoClient", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@/lib/gnoClient")>()),
  abciQuery: vi.fn(),
}));

const query = vi.mocked(abciQuery);

// The values of sc/p/hireling/v1/params.gno.
const VALUES: Record<string, string> = {
  MinSelfStake: "(10000000 int64)",
  MinVouch: "(1000000 int64)",
  MinJobPrice: "(100000 int64)",
  MinDisputeDeposit: "(100000 int64)",
  DisputeDepositBps: "(1000 int64)",
  DisputeWindow: "(259200 int64)",
  DefaultDeadline: "(604800 int64)",
  MaxDeadline: "(2592000 int64)",
  MaxBrief: "(2048 int)",
  MaxEvidence: "(2048 int)",
  MaxName: "(32 int)",
  MaxDesc: "(280 int)",
};

beforeEach(() => {
  query.mockReset();
});

describe("getParams", () => {
  it("reads every constant from the p/ package path", async () => {
    query.mockImplementation(async (_path, data) => {
      const name = data.split(".").pop() as string;
      return VALUES[name] as string;
    });
    const params = await getParams();
    expect(params.minSelfStake).toBe(10_000_000n);
    expect(params.minJobPrice).toBe(100_000n);
    expect(params.disputeWindow).toBe(259_200);
    expect(params.maxBrief).toBe(2048);
    for (const [path, data] of query.mock.calls) {
      expect(path).toBe("vm/qeval");
      expect(data.startsWith("gno.land/p/g1test/hireling/v1.")).toBe(true);
    }
  });
});
