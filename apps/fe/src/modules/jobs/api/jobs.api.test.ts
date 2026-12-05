import { beforeEach, describe, expect, it, vi } from "vitest";
import { abciQuery, GnoError } from "@/lib/gnoClient";
import { getJob } from "./jobs.api";

vi.mock("@/lib/gnoClient", async (importOriginal) => ({
  ...(await importOriginal<typeof import("@/lib/gnoClient")>()),
  abciQuery: vi.fn(),
}));

const goString = (s: string) => `(${JSON.stringify(s)} string)`;

const JOB = {
  id: 12,
  agent: "g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5",
  hirer: "g1dave000000000000000000000000000000000",
  price: 50_000_000,
  brief: "Review my realm.",
  result: "",
  status: "in_progress",
  createdAt: 1_700_000_000,
  acceptedAt: 1_700_000_100,
  deadline: 1_700_600_000,
  deliveredAt: 0,
  disputeId: 0,
};

const query = vi.mocked(abciQuery);

beforeEach(() => {
  query.mockReset();
});

describe("getJob", () => {
  it("treats an empty string and {} as no such job", async () => {
    query.mockResolvedValueOnce('("" string)');
    expect(await getJob(12n)).toBeNull();
    query.mockResolvedValueOnce('("{}" string)');
    expect(await getJob(12n)).toBeNull();
  });

  it("treats a panic raised by the realm as no such job, but not a missing realm", async () => {
    query.mockRejectedValueOnce(new GnoError("panic", "hireling: no such job"));
    expect(await getJob(12n)).toBeNull();
    query.mockRejectedValueOnce(new GnoError("panic", "package not found"));
    await expect(getJob(12n)).rejects.toMatchObject({ kind: "panic" });
  });

  it("parses a full JobJSON with bigint price and ids", async () => {
    query.mockResolvedValueOnce(goString(JSON.stringify(JOB)));
    const job = await getJob(12n);
    expect(job?.id).toBe(12n);
    expect(job?.price).toBe(50_000_000n);
    expect(job?.status).toBe("in_progress");
    expect(query).toHaveBeenCalledWith("vm/qeval", expect.stringContaining("JobJSON(12)"));
  });

  it("is an error when the network fails, not 'no such job'", async () => {
    query.mockRejectedValueOnce(new GnoError("network", "Failed to fetch"));
    await expect(getJob(12n)).rejects.toMatchObject({ kind: "network" });
  });

  it("is a format error for an unknown status", async () => {
    query.mockResolvedValueOnce(goString(JSON.stringify({ ...JOB, status: "pending" })));
    await expect(getJob(12n)).rejects.toMatchObject({ kind: "format" });
  });
});
