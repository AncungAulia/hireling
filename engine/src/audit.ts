import { MAX_RESULT_BYTES, renderFindings, truncateUtf8 } from "./findings";
import type { Auditor, Reviewer } from "./llm";
import { parseBrief, type Source } from "./source";

export const NO_REALM_RESULT = "Brief does not name a realm.";

const byteLen = (s: string) => new TextEncoder().encode(s).length;

// The AuditBot task: brief -> realm source -> LLM findings -> plain-text result.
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

  async review(brief: string): Promise<string> {
    const parsed = parseBrief(brief);
    if (!parsed) return truncateUtf8(NO_REALM_RESULT, this.maxResultBytes);
    const source = await this.fetchSource(parsed.realmPath);
    const { findings, verdict } = await this.llm.audit({
      realmPath: parsed.realmPath,
      criteria: parsed.criteria,
      files: source.files,
      cut: source.cut,
    });
    const note =
      source.cut.length > 0
        ? "\n" + truncateUtf8(`Not reviewed (size limit): ${source.cut.join(", ")}`, 300)
        : "";
    const body = renderFindings(findings, verdict, this.maxResultBytes - byteLen(note));
    return truncateUtf8(body + note, this.maxResultBytes);
  }
}
