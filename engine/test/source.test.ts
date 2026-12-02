import { describe, expect, test } from "bun:test";
import { fetchSource, parseBrief } from "../src/source";

describe("parseBrief", () => {
  test("finds exactly one realm path and keeps the brief as criteria", () => {
    const r = parseBrief("Please review gno.land/r/ns/board. Focus on auth.");
    expect(r).toEqual({
      realmPath: "gno.land/r/ns/board",
      criteria: "Please review gno.land/r/ns/board. Focus on auth.",
    });
  });
  test("same path twice is still one realm", () => {
    expect(parseBrief("gno.land/r/a/b and again gno.land/r/a/b")?.realmPath).toBe("gno.land/r/a/b");
  });
  test("no path gives null", () => {
    expect(parseBrief("review my code")).toBeNull();
    expect(parseBrief("see gno.land/p/ns/pkg")).toBeNull();
    expect(parseBrief("gno.land/r/")).toBeNull();
  });
  test("two different paths give null", () => {
    expect(parseBrief("gno.land/r/a/b vs gno.land/r/c/d")).toBeNull();
  });
});

function fakeQfile(files: Record<string, string>, realm = "gno.land/r/a/b") {
  const calls: string[] = [];
  const fn = async (data: string) => {
    calls.push(data);
    if (data === realm) return Object.keys(files).join("\n");
    const name = data.slice(realm.length + 1);
    if (data.startsWith(realm + "/") && name in files) return files[name]!;
    throw new Error("not found");
  };
  return { fn, calls };
}

describe("fetchSource", () => {
  test("lists files then reads each .gno file, skipping tests and non-gno", async () => {
    const q = fakeQfile({
      "a.gno": "package a",
      "a_test.gno": "package a",
      "b_filetest.gno": "x",
      "gnomod.toml": "module",
      "README.md": "hi",
      "z.gno": "package z",
    });
    const out = await fetchSource("gno.land/r/a/b", q.fn);
    expect(out.files.map((f) => f.name)).toEqual(["a.gno", "z.gno"]);
    expect(out.cut).toEqual([]);
    expect(q.calls).toEqual(["gno.land/r/a/b", "gno.land/r/a/b/a.gno", "gno.land/r/a/b/z.gno"]);
  });

  test("a byte budget cuts files and names them", async () => {
    const q = fakeQfile({ "a.gno": "a".repeat(30), "b.gno": "b".repeat(30), "c.gno": "c".repeat(30) });
    const out = await fetchSource("gno.land/r/a/b", q.fn, 50);
    const total = out.files.reduce((n, f) => n + new TextEncoder().encode(f.content).length, 0);
    expect(total).toBeLessThanOrEqual(50);
    expect(out.files[0]!.content).toBe("a".repeat(30));
    expect(out.cut).toEqual(["b.gno", "c.gno"]);
    expect(q.calls).not.toContain("gno.land/r/a/b/c.gno");
  });

  test("rejects an unusable listing without leaking details", async () => {
    const q = fakeQfile({});
    await expect(fetchSource("gno.land/r/a/b", q.fn)).rejects.toThrow("source: no .gno files");
    const bad = async () => {
      throw new Error("secret rpc detail");
    };
    const err = (await fetchSource("gno.land/r/a/b", bad).catch((e: Error) => e)) as Error;
    expect(err.message).toBe("source: cannot read realm");
  });
});
