import { z } from "zod";
import { ugnotSchema } from "@/lib/schemas";

const idSchema = z
  .number()
  .int()
  .nonnegative()
  .transform((v) => BigInt(v));

/** JobJSON of docs/interface.md (v1). Times are Unix seconds. */
export const jobSchema = z.object({
  id: idSchema,
  agent: z.string(),
  hirer: z.string(),
  price: ugnotSchema,
  brief: z.string(),
  result: z.string(),
  status: z.enum([
    "open",
    "in_progress",
    "delivered",
    "disputed",
    "completed",
    "cancelled",
    "refunded",
  ]),
  createdAt: z.number().int().nonnegative(),
  acceptedAt: z.number().int().nonnegative(),
  deadline: z.number().int().nonnegative(),
  deliveredAt: z.number().int().nonnegative(),
  disputeId: idSchema,
});

export type Job = z.infer<typeof jobSchema>;
