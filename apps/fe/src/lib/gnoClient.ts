// The one Gno RPC client (the equivalent of apiClient.ts). Reads go through ABCI queries over
// JSON-RPC. A failed query still answers HTTP 200 and puts the failure in ResponseBase.Error
// (docs/gno-notes.md section 8), so every reply is checked.
import { env } from "@/lib/env";

export type GnoErrorKind = "network" | "panic" | "format";

const MESSAGES: Record<GnoErrorKind, string> = {
  network: "The chain could not be reached.",
  panic: "The chain rejected the read.",
  format: "The chain answered in a shape this page does not understand.",
};

/** `message` is written for people. `detail` is the raw text, for logs only. */
export class GnoError extends Error {
  readonly kind: GnoErrorKind;
  readonly detail: string | undefined;

  constructor(kind: GnoErrorKind, detail?: string) {
    super(MESSAGES[kind]);
    this.name = "GnoError";
    this.kind = kind;
    this.detail = detail;
  }
}

type RpcReply = {
  error?: { message?: string; data?: string };
  result?: {
    response?: {
      ResponseBase?: {
        Error?: { value?: string; "@type"?: string } | null;
        Data?: string | null;
        Log?: string;
      };
    };
  };
};

function decodeBase64(b64: string): string {
  const binary = atob(b64);
  const bytes = Uint8Array.from(binary, (c) => c.charCodeAt(0));
  return new TextDecoder().decode(bytes);
}

function encodeBase64(text: string): string {
  const bytes = new TextEncoder().encode(text);
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary);
}

/** Runs one ABCI query and returns the decoded Data. */
export async function abciQuery(path: string, data: string): Promise<string> {
  let reply: RpcReply;
  try {
    const res = await fetch(env.rpcUrl, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify({
        jsonrpc: "2.0",
        id: 1,
        method: "abci_query",
        params: { path, data: encodeBase64(data) },
      }),
    });
    if (!res.ok) throw new GnoError("network", `HTTP ${res.status}`);
    reply = (await res.json()) as RpcReply;
  } catch (err) {
    if (err instanceof GnoError) throw err;
    throw new GnoError("network", err instanceof Error ? err.message : String(err));
  }

  if (reply.error) throw new GnoError("network", reply.error.message ?? "JSON-RPC error");
  const base = reply.result?.response?.ResponseBase;
  if (!base) throw new GnoError("format", "reply has no ResponseBase");
  if (base.Error) {
    throw new GnoError("panic", base.Error.value ?? base.Log ?? base.Error["@type"]);
  }
  if (typeof base.Data !== "string") throw new GnoError("format", "reply has no Data");
  return decodeBase64(base.Data);
}
