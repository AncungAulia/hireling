import { env } from "@/lib/env";
import { GnoError } from "@/lib/gnoClient";
import { qevalJson } from "@/lib/qeval";
import { isGnoAddress } from "@/lib/schemas";
import { profileSchema, type Profile } from "../schemas/profile.schema";

function isEmptyObject(json: unknown): boolean {
  return (
    typeof json === "object" &&
    json !== null &&
    !Array.isArray(json) &&
    Object.keys(json).length === 0
  );
}

/**
 * Reads ProfileJSON. `null` means the address is not registered: the realm answers "{}" (a
 * registration claim is not a profile). A network failure, a format problem or a missing realm is
 * an error, never "not registered". A panic the realm raises itself (its message starts with
 * "hireling: ") counts as "no profile"; any other chain error stays an error.
 */
export async function getProfile(addr: string): Promise<Profile | null> {
  // The address goes into the expression text, so it must be a plain g1 address.
  if (!isGnoAddress(addr)) throw new GnoError("format", "not a Gno address");
  let json: unknown;
  try {
    json = await qevalJson(env.realmPath, `ProfileJSON("${addr}")`);
  } catch (err) {
    if (err instanceof GnoError && err.kind === "panic" && err.detail?.includes("hireling: ")) {
      return null;
    }
    throw err;
  }
  if (json === null || isEmptyObject(json)) return null;
  const parsed = profileSchema.safeParse(json);
  if (!parsed.success) throw new GnoError("format", parsed.error.message);
  return parsed.data;
}
