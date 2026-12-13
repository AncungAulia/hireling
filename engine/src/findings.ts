export const MAX_RESULT_BYTES = 4096; // PRD OQ-4, interface MaxResult (default; the chain value overrides it)

export type Severity = "high" | "medium" | "low";

export interface Finding {
  file: string;
  line: number;
  severity: Severity;
  explanation: string;
}

export const SEVERITIES: readonly Severity[] = ["high", "medium", "low"];

const enc = new TextEncoder();
const byteLen = (s: string) => enc.encode(s).length;

// Cuts s to at most maxBytes of UTF-8 without splitting a character.
export function truncateUtf8(s: string, maxBytes: number): string {
  const bytes = enc.encode(s);
  if (bytes.length <= maxBytes) return s;
  let end = Math.max(0, maxBytes);
  while (end > 0 && ((bytes[end] ?? 0) & 0xc0) === 0x80) end--;
  return new TextDecoder().decode(bytes.subarray(0, end));
}

// Model output is untrusted text that ends up on a public page: flatten it to one
// plain line with no Markdown links, URLs or HTML.
export function clean(s: string): string {
  return s
    .replace(/\[([^\]]*)\]\([^)]*\)/g, "$1")
    .replace(/<[^>]*>/g, "")
    .replace(/\b(?:https?|ftp):\/\/\S+/gi, "")
    .replace(/\s+/g, " ")
    .trim();
}

const MAX_VERDICT_BYTES = 600;
const MAX_EXPLANATION_BYTES = 500;

/** Plain text, at most maxBytes of UTF-8. Ends with "N more findings not shown" on overflow. */
export function renderFindings(findings: Finding[], verdict: string, maxBytes = MAX_RESULT_BYTES): string {
  const head = `Verdict: ${truncateUtf8(clean(verdict), MAX_VERDICT_BYTES)}`;
  if (findings.length === 0) return truncateUtf8(`${head}\nNo findings.`, maxBytes);

  const sorted = [...findings].sort((a, b) => SEVERITIES.indexOf(a.severity) - SEVERITIES.indexOf(b.severity));
  let text = head;
  let shown = 0;
  for (const f of sorted) {
    const explanation = truncateUtf8(clean(f.explanation), MAX_EXPLANATION_BYTES);
    const line = `${shown + 1}. ${f.severity.toUpperCase()} ${clean(f.file)}:${f.line} ${explanation}`;
    const remaining = sorted.length - (shown + 1);
    const tail = remaining > 0 ? `\n${remaining} more findings not shown` : "";
    if (byteLen(`${text}\n${line}${tail}`) > maxBytes) break;
    text += `\n${line}`;
    shown++;
  }
  if (shown < sorted.length) text += `\n${sorted.length - shown} more findings not shown`;
  return truncateUtf8(text, maxBytes);
}
