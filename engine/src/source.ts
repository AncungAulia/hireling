import { truncateUtf8 } from "./findings";

export const SOURCE_BUDGET_BYTES = 48 * 1024;

export interface SourceFile {
  name: string;
  content: string;
}

export interface Source {
  files: SourceFile[];
  /** Files that were cut or not read because of the byte budget. */
  cut: string[];
}

/** One `vm/qfile` query: data is a realm path (file list) or `<realm>/<file>` (file body). */
export type QFile = (data: string) => Promise<string>;

const REALM = /gno\.land\/r\/[a-z0-9_]+(?:\/[a-z0-9_]+)*/g;

/** The brief must name exactly one realm path; otherwise null. */
export function parseBrief(brief: string): { realmPath: string; criteria: string } | null {
  const paths = new Set(brief.match(REALM) ?? []);
  if (paths.size !== 1) return null;
  return { realmPath: [...paths][0] as string, criteria: brief.trim() };
}

const SAFE_NAME = /^[A-Za-z0-9_.-]+\.gno$/;
const isTestFile = (n: string) => n.endsWith("_test.gno") || n.endsWith("_filetest.gno");
const byteLen = (s: string) => new TextEncoder().encode(s).length;

export async function fetchSource(
  realmPath: string,
  qfile: QFile,
  budgetBytes = SOURCE_BUDGET_BYTES,
): Promise<Source> {
  let names: string[];
  try {
    names = (await qfile(realmPath))
      .split("\n")
      .map((n) => n.trim())
      .filter((n) => SAFE_NAME.test(n) && !isTestFile(n))
      .sort();
  } catch {
    throw new Error("source: cannot read realm");
  }
  if (names.length === 0) throw new Error("source: no .gno files");

  const files: SourceFile[] = [];
  const cut: string[] = [];
  let left = budgetBytes;
  for (const name of names) {
    if (left <= 0) {
      cut.push(name);
      continue;
    }
    let content: string;
    try {
      content = await qfile(`${realmPath}/${name}`);
    } catch {
      throw new Error("source: cannot read realm");
    }
    if (byteLen(content) > left) {
      content = truncateUtf8(content, left);
      cut.push(name);
    }
    left -= byteLen(content);
    files.push({ name, content });
  }
  return { files, cut };
}
