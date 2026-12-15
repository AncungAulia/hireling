import { beforeEach, describe, expect, it, vi } from "vitest";
import { abciQuery, GnoError } from "@/lib/gnoClient";
import { getRealmFigures } from "./realm.api";

vi.mock("@/lib/gnoClient", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@/lib/gnoClient")>()),
  abciQuery: vi.fn(),
}));

const query = vi.mocked(abciQuery);

function answer(solvency: string, treasury: string) {
  query.mockImplementation(async (_path, data) =>
    data.endsWith("SolvencyJSON()") ? solvency : treasury,
  );
}

beforeEach(() => {
  query.mockReset();
});

describe("getRealmFigures", () => {
  it("reads held from SolvencyJSON and the Treasury balance from the realm", async () => {
    // As read on Onyx on 15 Dec.
    answer('("{\\"held\\":66000000,\\"owed\\":66000000}" string)', "(0 int64)");
    await expect(getRealmFigures()).resolves.toEqual({ held: 66_000_000n, treasury: 0n });
    for (const [path, data] of query.mock.calls) {
      expect(path).toBe("vm/qeval");
      expect(data.startsWith("gno.land/r/g1test/hireling/v1.")).toBe(true);
    }
  });

  it("is an error when SolvencyJSON has no held amount", async () => {
    answer('("{\\"owed\\":1}" string)', "(0 int64)");
    await expect(getRealmFigures()).rejects.toBeInstanceOf(GnoError);
  });

  it("is an error when a read fails, never a sample figure", async () => {
    query.mockRejectedValue(new GnoError("network", "down"));
    await expect(getRealmFigures()).rejects.toBeInstanceOf(GnoError);
  });
});
