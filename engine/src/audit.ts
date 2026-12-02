import { MAX_RESULT_BYTES, renderFindings, truncateUtf8 } from "./findings";
import { BriefRejected, type Auditor, type Reviewer } from "./llm";
import { parseBrief, type Source } from "./source";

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

  // A brief without exactly one realm is never accepted and never answered with a fixed text:
  // a delivered text would be paid as finished work.
  private parse(brief: string): { realmPath: string; criteria: string } {
    const parsed = parseBrief(brief);
    if (!parsed) throw new BriefRejected("brief does not name exactly one realm");
    return parsed;
  }

  /** Before AcceptJob: the brief names one realm and its source is readable. */
  async check(brief: string): Promise<void> {
    await this.fetchSource(this.parse(brief).realmPath);
  }

  async review(brief: string): Promise<string> {
    const parsed = this.parse(brief);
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
