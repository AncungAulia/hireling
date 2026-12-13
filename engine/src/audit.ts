import { MAX_RESULT_BYTES, renderFindings, truncateUtf8 } from "./findings";
import { BriefRejected, type Auditor, type Reviewer } from "./llm";
import { parseBrief, type Source } from "./source";

const byteLen = (s: string) => new TextEncoder().encode(s).length;

/**
 * The brief must name exactly one realm, else BriefRejected. Such a brief is never accepted and never
 * answered with a fixed text: a delivered text would be paid as finished work. Shared by every skill.
 */
export function requireOneRealm(brief: string): { realmPath: string; criteria: string } {
  const parsed = parseBrief(brief);
  if (!parsed) throw new BriefRejected("brief does not name exactly one realm");
  return parsed;
}

/** "\n<label>: a.gno, b.gno" for the files cut by the source budget, or "" when none were cut. */
export function cutNote(label: string, cut: string[]): string {
  return cut.length > 0 ? "\n" + truncateUtf8(`${label}: ${cut.join(", ")}`, 300) : "";
}

// The Auditor task: brief -> realm source -> LLM findings -> plain-text result.
export class AuditReviewer implements Reviewer {
  private readonly llm: Auditor;
  private readonly fetchSource: (realmPath: string) => Promise<Source>;
  private readonly maxResultBytes: number;

  constructor(opts: {
    llm: Auditor;
    fetchSource: (realmPath: string) => Promise<Source>;
    maxResultBytes?: number;
  }) {
    this.llm = opts.llm;
    this.fetchSource = opts.fetchSource;
    this.maxResultBytes = opts.maxResultBytes ?? MAX_RESULT_BYTES;
  }

  /** Before AcceptJob: the brief names one realm and its source is readable. */
  async check(brief: string): Promise<void> {
    await this.fetchSource(requireOneRealm(brief).realmPath);
  }

  async review(brief: string): Promise<string> {
    const parsed = requireOneRealm(brief);
    const source = await this.fetchSource(parsed.realmPath);
    const { findings, verdict } = await this.llm.audit({
      realmPath: parsed.realmPath,
      criteria: parsed.criteria,
      files: source.files,
      cut: source.cut,
    });
    const note = cutNote("Not reviewed (size limit)", source.cut);
    const body = renderFindings(findings, verdict, this.maxResultBytes - byteLen(note));
    return truncateUtf8(body + note, this.maxResultBytes);
  }
}
