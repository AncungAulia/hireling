// Parsers for `vm/qeval` output, ported from engine/src/qeval.ts (the two packages are separate,
// so this is a copy, not an import).
import { abciQuery, GnoError } from "@/lib/gnoClient";

/** Evaluates `<pkgPath>.<expr>` and returns the raw `(value type)` text. */
export function qeval(pkgPath: string, expr: string): Promise<string> {
  return abciQuery("vm/qeval", `${pkgPath}.${expr}`);
}

function fail(msg: string, input?: string): never {
  const snippet =
    input === undefined ? "" : ` (input starts: ${JSON.stringify(input.slice(0, 80))})`;
  throw new GnoError("format", `qeval: ${msg}${snippet}`);
}

const WRAPPER = /^\s*\("([\s\S]*)" string\)\s*$/;
const SIMPLE: Record<string, string> = {
  a: "\x07",
  b: "\b",
  f: "\f",
  n: "\n",
  r: "\r",
  t: "\t",
  v: "\v",
  "\\": "\\",
  '"': '"',
  "'": "'",
};

function hex(body: string, i: number, n: number, raw: string): number {
  const h = body.slice(i, i + n);
  if (h.length !== n || !/^[0-9a-fA-F]+$/.test(h)) fail("bad hex escape", raw);
  return parseInt(h, 16);
}

/** Parses `("<Go %q string>" string)` into the unescaped string. */
export function parseQevalString(raw: string): string {
  const m = WRAPPER.exec(raw);
  if (!m) fail("unexpected output format", raw);
  const body = m[1] as string;
  // Go %q emits hex and octal escapes for raw bytes: build bytes, decode once.
  const enc = new TextEncoder();
  const out: number[] = [];
  const pushText = (t: string) => out.push(...enc.encode(t));
  for (let i = 0; i < body.length; i++) {
    const c = body[i] as string;
    if (c !== "\\") {
      const cp = body.codePointAt(i) as number;
      pushText(String.fromCodePoint(cp));
      if (cp > 0xffff) i++;
      continue;
    }
    const e = body[++i];
    if (e === undefined) fail("dangling backslash", raw);
    if (e in SIMPLE) {
      pushText(SIMPLE[e] as string);
    } else if (e === "x") {
      out.push(hex(body, i + 1, 2, raw));
      i += 2;
    } else if (e === "u" || e === "U") {
      const n = e === "u" ? 4 : 8;
      const cp = hex(body, i + 1, n, raw);
      if (cp > 0x10ffff) fail("code point out of range", raw);
      if (cp >= 0xd800 && cp <= 0xdfff) fail("surrogate code point", raw);
      pushText(String.fromCodePoint(cp));
      i += n;
    } else if (e >= "0" && e <= "7") {
      const o = body.slice(i, i + 3);
      if (!/^[0-7]{3}$/.test(o)) fail("bad octal escape", raw);
      const v = parseInt(o, 8);
      if (v > 255) fail("octal escape out of range", raw);
      out.push(v);
      i += 2;
    } else {
      fail("bad escape", raw);
    }
  }
  return new TextDecoder().decode(new Uint8Array(out));
}

/** Parses `(10000000 int64)` and the other signed or unsigned integer forms. */
export function parseQevalInt(raw: string): bigint {
  const m = /^\s*\((-?\d+) u?int(?:8|16|32|64)?\)\s*$/.exec(raw);
  if (!m) fail("unexpected integer format", raw);
  return BigInt(m[1] as string);
}

/** Parses `(true bool)` and `(false bool)`. */
export function parseQevalBool(raw: string): boolean {
  const m = /^\s*\((true|false) bool\)\s*$/.exec(raw);
  if (!m) fail("unexpected bool format", raw);
  return m[1] === "true";
}

/** Evaluates a read function that returns a JSON string and parses the JSON. */
export async function qevalJson(pkgPath: string, expr: string): Promise<unknown> {
  const text = parseQevalString(await qeval(pkgPath, expr));
  if (text.trim() === "") return null;
  try {
    return JSON.parse(text);
  } catch {
    return fail("result is not valid JSON", text);
  }
}
