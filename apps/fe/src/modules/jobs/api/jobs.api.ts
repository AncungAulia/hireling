import { env } from "@/lib/env";
import { GnoError } from "@/lib/gnoClient";
import { qevalJson } from "@/lib/qeval";
import { jobSchema, type Job } from "../schemas/job.schema";

function isEmptyObject(json: unknown): boolean {
  return (
    typeof json === "object" &&
    json !== null &&
    !Array.isArray(json) &&
    Object.keys(json).length === 0
  );
}

/** Reads JobJSON. `null` means there is no such job (the realm answers "{}"). */
export async function getJob(id: bigint): Promise<Job | null> {
  if (id < 0n) throw new GnoError("format", "job id is negative");
  let json: unknown;
  try {
    json = await qevalJson(env.realmPath, `JobJSON(${id.toString()})`);
  } catch (err) {
    if (err instanceof GnoError && err.kind === "panic" && err.detail?.includes("hireling: ")) {
      return null;
    }
    throw err;
  }
  if (json === null || isEmptyObject(json)) return null;
  const parsed = jobSchema.safeParse(json);
  if (!parsed.success) throw new GnoError("format", parsed.error.message);
  return parsed.data;
}
