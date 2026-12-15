import { env } from "@/lib/env";
import { GnoError } from "@/lib/gnoClient";
import { parseQevalInt, qeval, qevalJson } from "@/lib/qeval";
import { solvencySchema, type RealmFigures } from "../schemas/realm.schema";

/**
 * Reads SolvencyJSON() and TreasuryBalance() from the realm. Both are deployed in v1 on Onyx
 * (read on 11 Dec). Any failure is an error: the landing never shows a sample figure instead.
 */
export async function getRealmFigures(): Promise<RealmFigures> {
  const [solvency, treasury] = await Promise.all([
    qevalJson(env.realmPath, "SolvencyJSON()"),
    qeval(env.realmPath, "TreasuryBalance()").then(parseQevalInt),
  ]);
  const parsed = solvencySchema.safeParse(solvency);
  if (!parsed.success) throw new GnoError("format", parsed.error.message);
  if (treasury < 0n) throw new GnoError("format", "negative Treasury balance");
  return { held: parsed.data.held, treasury };
}
