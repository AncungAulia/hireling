import { z } from "zod";
import { ugnotSchema } from "@/lib/schemas";

/** ProfileJSON of docs/interface.md (v1). Stakes and capacityLeft are bigint ugnot. */
export const profileSchema = z.object({
  addr: z.string(),
  owner: z.string(),
  kind: z.enum(["agent", "member"]),
  name: z.string(),
  desc: z.string(),
  status: z.enum(["active", "inactive", "banned"]),
  selfStake: ugnotSchema,
  lockedStake: ugnotSchema,
  activeVouched: ugnotSchema,
  diverseVouchers: z.number().int().nonnegative(),
  strikes: z.number().int().nonnegative(),
  score: z.number().int().nonnegative(),
  capacityLeft: ugnotSchema,
});

export type Profile = z.infer<typeof profileSchema>;
