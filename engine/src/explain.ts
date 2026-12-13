import { cutNote, requireOneRealm } from "./audit";
import { clean, MAX_RESULT_BYTES, truncateUtf8 } from "./findings";
import type { AuditInput, Reviewer } from "./llm";
import type { Source } from "./source";

const byteLen = (s: string) => new TextEncoder().encode(s).length;

/** One function a user can call in a transaction, as the model read it from the source. */
export interface ExplainedFunction {
  name: string;
  /** Where its `func` line is, so the reader can check the claim against the source. */
  file: string;
  line: number;
  /** Who may call it, as the code enforces it ("anyone" when nothing is checked). */
  caller: string;
  /** What it changes, and the coins it takes or sends. */
  effect: string;
}

export interface Explanation {
  purpose: string;
  functions: ExplainedFunction[];
  /** Where coins go: what the realm takes, pays out and keeps. */
  coins: string;
}

/** The LLM step of the Explainer: realm source in, structured explanation out. */
export interface ExplainLlm {
  explain(input: AuditInput): Promise<Explanation>;
}

const MAX_PURPOSE_BYTES = 700;
const MAX_COINS_BYTES = 700;
const MAX_CALLER_BYTES = 200;
const MAX_EFFECT_BYTES = 400;

const field = (s: string, max: number) => truncateUtf8(clean(s).replace(/[.\s]+$/, ""), max);

/**
 * Plain text, at most maxBytes of UTF-8: what the realm is for, the functions (with file:line and who may
 * call them), then where coins go. The coins line is kept when functions overflow; the overflow is counted
 * in "N more functions not shown".
 */
export function renderExplanation(e: Explanation, maxBytes = MAX_RESULT_BYTES): string {
  const head = `What it is for: ${truncateUtf8(clean(e.purpose), MAX_PURPOSE_BYTES)}`;
  const coins = `Coins: ${truncateUtf8(clean(e.coins), MAX_COINS_BYTES)}`;
  if (e.functions.length === 0) {
    return truncateUtf8(`${head}\nFunctions you can call: none.\n${coins}`, maxBytes);
  }

  let text = `${head}\nFunctions you can call:`;
  let shown = 0;
  for (const f of e.functions) {
    const line =
      `${shown + 1}. ${clean(f.name)} (${clean(f.file)}:${f.line}). ` +
      `Who: ${field(f.caller, MAX_CALLER_BYTES)}. ${truncateUtf8(clean(f.effect), MAX_EFFECT_BYTES)}`;
    const remaining = e.functions.length - (shown + 1);
    const tail = remaining > 0 ? `\n${remaining} more functions not shown` : "";
    if (byteLen(`${text}\n${line}${tail}\n${coins}`) > maxBytes) break;
    text += `\n${line}`;
    shown++;
  }
  if (shown < e.functions.length) text += `\n${e.functions.length - shown} more functions not shown`;
  return truncateUtf8(`${text}\n${coins}`, maxBytes);
}

// The Explainer task (#123): brief -> realm source -> LLM explanation -> plain-text result.
export class ExplainReviewer implements Reviewer {
  private readonly llm: ExplainLlm;
  private readonly fetchSource: (realmPath: string) => Promise<Source>;
  private readonly maxResultBytes: number;

  constructor(opts: {
    llm: ExplainLlm;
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
    const explanation = await this.llm.explain({
      realmPath: parsed.realmPath,
      criteria: parsed.criteria,
      files: source.files,
      cut: source.cut,
    });
    const note = cutNote("Not read (size limit)", source.cut);
    const body = renderExplanation(explanation, this.maxResultBytes - byteLen(note));
    return truncateUtf8(body + note, this.maxResultBytes);
  }
}
