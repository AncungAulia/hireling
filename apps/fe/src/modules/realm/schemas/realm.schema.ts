import { z } from "zod";
import { ugnotSchema } from "@/lib/schemas";

/** SolvencyJSON(): what the realm holds and what it owes, in ugnot. */
export const solvencySchema = z.object({ held: ugnotSchema, owed: ugnotSchema });

/** The realm-wide figures the landing shows. Amounts are bigint ugnot. */
export type RealmFigures = {
  /** GNOT the realm holds: stakes, escrow and unpaid rewards. */
  held: bigint;
  /** GNOT in the Guild Treasury, from job fees. */
  treasury: bigint;
};
