import { mkdirSync, readFileSync, renameSync, writeFileSync } from "node:fs";
import { dirname } from "node:path";

export interface BackoffPolicy {
  /** First delay in seconds; it doubles after each failure. */
  baseS: number;
  /** Longest delay in seconds. */
  maxS: number;
}

interface Entry {
  failures: number;
  /** Unix seconds: no retry before this time. */
  until: number;
}

export interface AttemptStore {
  load(): Record<string, Entry>;
  save(entries: Record<string, Entry>): void;
}

export type Gate = "ok" | "wait" | "exhausted";

/**
 * Per-key failure counter with exponential backoff and an attempt limit. Keys look like
 * `accept:12`: step, then job id. Times are unix seconds from the chain clock.
 * With a store, counters survive a restart; the store holds numbers only.
 */
export class Attempts {
  private readonly policy: BackoffPolicy;
  private readonly store: AttemptStore | undefined;
  private entries: Record<string, Entry>;

  constructor(opts: { policy: BackoffPolicy; store?: AttemptStore }) {
    this.policy = opts.policy;
    this.store = opts.store;
    this.entries = this.store?.load() ?? {};
  }

  gate(key: string, now: number, maxAttempts: number): Gate {
    const e = this.entries[key];
    if (!e) return "ok";
    if (e.failures >= maxAttempts) return "exhausted";
    return now < e.until ? "wait" : "ok";
  }

  /** Records a failed attempt and returns the failure count. */
  fail(key: string, now: number): number {
    const failures = (this.entries[key]?.failures ?? 0) + 1;
    const delay = Math.min(this.policy.baseS * 2 ** (failures - 1), this.policy.maxS);
    this.entries[key] = { failures, until: now + delay };
    this.persist();
    return failures;
  }

  reset(key: string): void {
    if (!(key in this.entries)) return;
    delete this.entries[key];
    this.persist();
  }

  /** Drops entries whose job id is not in `live` (the job closed). */
  prune(live: Set<bigint>): void {
    let changed = false;
    for (const key of Object.keys(this.entries)) {
      const id = key.slice(key.indexOf(":") + 1);
      if (!/^\d+$/.test(id) || !live.has(BigInt(id))) {
        delete this.entries[key];
        changed = true;
      }
    }
    if (changed) this.persist();
  }

  private persist(): void {
    try {
      this.store?.save(this.entries);
    } catch {
      // A state file that cannot be written must not stop the runner; the in-memory counters still work.
    }
  }
}

/** JSON file store. A missing or corrupt file means "no history". */
export class FileAttemptStore implements AttemptStore {
  constructor(private readonly path: string) {}

  load(): Record<string, Entry> {
    try {
      const o: unknown = JSON.parse(readFileSync(this.path, "utf8"));
      if (typeof o !== "object" || o === null || Array.isArray(o)) return {};
      const out: Record<string, Entry> = {};
      for (const [k, v] of Object.entries(o)) {
        const e = v as Partial<Entry>;
        if (Number.isInteger(e.failures) && Number.isFinite(e.until)) out[k] = { failures: e.failures!, until: e.until! };
      }
      return out;
    } catch {
      return {};
    }
  }

  save(entries: Record<string, Entry>): void {
    mkdirSync(dirname(this.path), { recursive: true });
    const tmp = `${this.path}.tmp`;
    writeFileSync(tmp, JSON.stringify(entries));
    renameSync(tmp, this.path);
  }
}
