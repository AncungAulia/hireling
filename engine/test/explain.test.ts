import { describe, expect, test } from "bun:test";
import { ExplainReviewer, renderExplanation, type Explanation, type ExplainLlm } from "../src/explain";
import { BriefRejected } from "../src/llm";

const bytes = (s: string) => new TextEncoder().encode(s).length;

const sample: Explanation = {
  purpose: "A guest book. Anyone can sign it; the owner can clear it.",
  functions: [
    { name: "Sign", file: "book.gno", line: 12, caller: "anyone", effect: "Adds the message to the list." },
    {
      name: "Clear",
      file: "book.gno",
      line: 30,
      caller: "only the owner (checked against cur.Previous().Address())",
      effect: "Removes every message.",
    },
  ],
  coins: "The realm takes no coins and sends none.",
};

function setup(opts: { cut?: string[]; maxResultBytes?: number; answer?: Explanation } = {}) {
  const asked: unknown[] = [];
  const queried: string[] = [];
  const llm: ExplainLlm = {
    async explain(input) {
      asked.push(input);
      return opts.answer ?? sample;
    },
  };
  const fetchSource = async (realm: string) => {
    queried.push(realm);
    return { files: [{ name: "book.gno", content: "package book" }], cut: opts.cut ?? [] };
  };
  return { asked, queried, reviewer: new ExplainReviewer({ llm, fetchSource, maxResultBytes: opts.maxResultBytes }) };
}

describe("renderExplanation", () => {
  test("plain text: purpose, each function with its caller and line, then coins", () => {
    const out = renderExplanation(sample);
    expect(out).toBe(
      [
        "What it is for: A guest book. Anyone can sign it; the owner can clear it.",
        "Functions you can call:",
        "1. Sign (book.gno:12). Who: anyone. Adds the message to the list.",
        "2. Clear (book.gno:30). Who: only the owner (checked against cur.Previous().Address()). Removes every message.",
        "Coins: The realm takes no coins and sends none.",
      ].join("\n"),
    );
  });

  test("a realm with no callable functions says so", () => {
    const out = renderExplanation({ ...sample, functions: [] });
    expect(out).toContain("Functions you can call: none.");
  });

  test("strips links, URLs, HTML and line breaks from model text", () => {
    const out = renderExplanation({
      purpose: "See [docs](https://evil.example) <b>now</b>\nplease https://x.example/a",
      functions: [{ name: "A<script>", file: "a.gno", line: 1, caller: "any\none", effect: "[x](y) done" }],
      coins: "None <img src=x>.",
    });
    expect(out).not.toMatch(/https?:|<|>|\]\(/);
    expect(out.split("\n")).toHaveLength(4);
    expect(out).toContain("What it is for: See docs now please");
    expect(out).toContain("1. A (a.gno:1). Who: any one. x done");
  });

  test("too many functions: stays under the cap, keeps the coins line, says how many were left out", () => {
    const many = Array.from({ length: 80 }, (_, i) => ({
      name: `Fn${i}`,
      file: "big.gno",
      line: i + 1,
      caller: "anyone",
      effect: "Does something with a fairly long explanation. ".repeat(3),
    }));
    const out = renderExplanation({ ...sample, functions: many }, 4096);
    expect(bytes(out)).toBeLessThanOrEqual(4096);
    expect(out).toMatch(/\n\d+ more functions not shown\nCoins: /);
    expect(out.endsWith("Coins: The realm takes no coins and sends none.")).toBe(true);
  });

  test("never exceeds a small cap, even with long fields", () => {
    const long = "é".repeat(2000);
    const out = renderExplanation({ purpose: long, functions: sample.functions, coins: long }, 300);
    expect(bytes(out)).toBeLessThanOrEqual(300);
    expect(out.includes("�")).toBe(false);
  });
});

describe("ExplainReviewer", () => {
  test("no realm in the brief: check and review reject it without reading or asking the LLM", async () => {
    const { reviewer, asked, queried } = setup();
    await expect(reviewer.check("explain my code")).rejects.toBeInstanceOf(BriefRejected);
    await expect(reviewer.review("explain my code")).rejects.toBeInstanceOf(BriefRejected);
    await expect(reviewer.check("gno.land/r/a/b vs gno.land/r/c/d")).rejects.toBeInstanceOf(BriefRejected);
    expect(asked).toHaveLength(0);
    expect(queried).toHaveLength(0);
  });

  test("check reads the source only", async () => {
    const { reviewer, asked, queried } = setup();
    await reviewer.check("explain gno.land/r/a/book");
    expect(queried).toEqual(["gno.land/r/a/book"]);
    expect(asked).toHaveLength(0);
  });

  test("review sends the realm, the brief and the source, and renders the answer", async () => {
    const { reviewer, asked } = setup();
    const out = await reviewer.review("what does gno.land/r/a/book do?");
    expect(asked).toEqual([
      {
        realmPath: "gno.land/r/a/book",
        criteria: "what does gno.land/r/a/book do?",
        files: [{ name: "book.gno", content: "package book" }],
        cut: [],
      },
    ]);
    expect(out).toBe(renderExplanation(sample));
  });

  test("names the files it could not read, within the cap", async () => {
    const { reviewer } = setup({ cut: ["big.gno"], maxResultBytes: 4096 });
    const out = await reviewer.review("explain gno.land/r/a/book");
    expect(out.endsWith("\nNot read (size limit): big.gno")).toBe(true);
    expect(bytes(out)).toBeLessThanOrEqual(4096);
  });

  test("honours a smaller result cap", async () => {
    const { reviewer } = setup({ cut: ["x.gno"], maxResultBytes: 120 });
    expect(bytes(await reviewer.review("explain gno.land/r/a/book"))).toBeLessThanOrEqual(120);
  });
});
