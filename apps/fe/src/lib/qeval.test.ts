import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { afterEach, describe, expect, it, vi } from "vitest";
import { GnoError } from "./gnoClient";
import { parseQevalBool, parseQevalInt, parseQevalString, qeval } from "./qeval";
import rpcBool from "./__fixtures__/rpc-bool.json";
import rpcErrorExpr from "./__fixtures__/rpc-error-expr.json";
import rpcErrorNoPkg from "./__fixtures__/rpc-error-nopkg.json";
import rpcInt64 from "./__fixtures__/rpc-int64.json";
import rpcString from "./__fixtures__/rpc-string.json";

const fixture = (name: string) =>
  readFileSync(resolve(process.cwd(), "src/lib/__fixtures__", name), "utf8");

/** The raw detail of the GnoError a call throws (the message itself is written for people). */
function detailOf(fn: () => unknown): string {
  try {
    fn();
  } catch (err) {
    return (err as GnoError).detail ?? "";
  }
  return "did not throw";
}

function stubFetch(impl: () => Promise<Response>) {
  const fn = vi.fn(impl);
  vi.stubGlobal("fetch", fn);
  return fn;
}

const jsonReply = (body: unknown, status = 200) =>
  Promise.resolve(new Response(JSON.stringify(body), { status }));

afterEach(() => vi.unstubAllGlobals());

describe("parseQevalString (the engine fixtures)", () => {
  it("reads the same strings the engine test expects", () => {
    const long = parseQevalString(fixture("qeval-string.txt"));
    expect(long.startsWith("# GovDAO\n## Members\n")).toBe(true);
    expect(long).toContain("Prop #43 - Set validators gno\\-core\\-validator\\-1");
    expect(long.endsWith("**1** | [2](?page=2) | [3](?page=3) | … | [9](?page=9)")).toBe(true);
    expect(parseQevalString(fixture("qeval-string-simple.txt"))).toBe(
      "# Gno.land's blog\n\nNo posts.",
    );
  });

  it("decodes Go escapes as UTF-8 bytes", () => {
    expect(parseQevalString(String.raw`("{\"id\":1}" string)`)).toBe('{"id":1}');
    expect(parseQevalString(String.raw`("\xc3\xa9" string)`)).toBe("é");
    expect(parseQevalString(String.raw`("\303\251" string)`)).toBe("é");
    expect(parseQevalString(String.raw`("\U0001F600" string)`)).toBe("😀");
  });

  it("rejects what is not a string", () => {
    expect(() => parseQevalString("(42 int64)")).toThrow(GnoError);
    const surrogate = String.raw`("\ud800" string)`;
    expect(detailOf(() => parseQevalString(surrogate))).toMatch(/surrogate/);
  });
});

describe("parseQevalInt and parseQevalBool", () => {
  it("parses typed constants", () => {
    expect(parseQevalInt("(42 int64)")).toBe(42n);
    expect(parseQevalInt("(10000000 int64)\n")).toBe(10_000_000n);
    expect(parseQevalBool("(true bool)")).toBe(true);
    expect(parseQevalBool("(false bool)")).toBe(false);
  });

  it("throws a format error on anything else", () => {
    expect(() => parseQevalInt('("x" string)')).toThrowError(
      expect.objectContaining({ kind: "format" }),
    );
    expect(() => parseQevalBool("(1 int)")).toThrowError(
      expect.objectContaining({ kind: "format" }),
    );
  });
});

describe("qeval over JSON-RPC (replies captured from Onyx)", () => {
  it("returns the decoded int64, bool and string data", async () => {
    stubFetch(() => jsonReply(rpcInt64));
    expect(parseQevalInt(await qeval("gno.land/p/x/hireling/v0", "MinSelfStake"))).toBe(
      10_000_000n,
    );
    stubFetch(() => jsonReply(rpcBool));
    expect(parseQevalBool(await qeval("gno.land/r/x/hireling/v0", 'IsTrusted("g1", 1)'))).toBe(
      false,
    );
    stubFetch(() => jsonReply(rpcString));
    expect(parseQevalString(await qeval("gno.land/r/x/hireling/v0", 'ProfileJSON("g1")'))).toBe(
      "{}",
    );
  });

  it("sends an abci_query for vm/qeval with base64 data", async () => {
    const fetchMock = stubFetch(() => jsonReply(rpcInt64));
    await qeval("gno.land/p/x/hireling/v1", "MinVouch");
    const init = (fetchMock.mock.calls[0] as unknown as [string, RequestInit])[1];
    const body = JSON.parse(init.body as string);
    expect(body.method).toBe("abci_query");
    expect(body.params.path).toBe("vm/qeval");
    expect(atob(body.params.data)).toBe("gno.land/p/x/hireling/v1.MinVouch");
  });

  it("treats a ResponseBase.Error on HTTP 200 as a panic, not as data", async () => {
    stubFetch(() => jsonReply(rpcErrorNoPkg));
    await expect(qeval("gno.land/r/x/hireling/v1", "ProfileJSON()")).rejects.toMatchObject({
      kind: "panic",
    });
    stubFetch(() => jsonReply(rpcErrorExpr));
    await expect(qeval("gno.land/r/x/hireling/v0", "TreasuryBalance(1)")).rejects.toMatchObject({
      kind: "panic",
    });
  });

  it("maps a failed request, an HTTP error and a JSON-RPC error to a network error", async () => {
    stubFetch(() => Promise.reject(new TypeError("Failed to fetch")));
    await expect(qeval("p", "x")).rejects.toMatchObject({ kind: "network" });
    stubFetch(() => jsonReply({}, 502));
    await expect(qeval("p", "x")).rejects.toMatchObject({ kind: "network" });
    stubFetch(() => jsonReply({ jsonrpc: "2.0", id: 1, error: { message: "boom" } }));
    await expect(qeval("p", "x")).rejects.toMatchObject({ kind: "network" });
  });

  it("reports a reply without Data as a format error", async () => {
    stubFetch(() =>
      jsonReply({ result: { response: { ResponseBase: { Error: null, Data: null } } } }),
    );
    await expect(qeval("p", "x")).rejects.toMatchObject({ kind: "format" });
  });
});
