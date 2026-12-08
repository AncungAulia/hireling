import { z } from "zod";

/** An amount in ugnot. The chain writes it as a JSON number; a numeric string is accepted too. */
export const ugnotSchema = z
  .union([z.number().int().nonnegative(), z.string().regex(/^\d+$/)])
  .transform((v) => BigInt(v));

/** A Gno address: g1 followed by 38 lowercase bech32 characters. */
export const GNO_ADDRESS = /^g1[02-9ac-hj-np-z]{38}$/;

export function isGnoAddress(s: string): boolean {
  return GNO_ADDRESS.test(s);
}
