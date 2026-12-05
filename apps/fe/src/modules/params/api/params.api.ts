import { env } from "@/lib/env";
import { GnoError } from "@/lib/gnoClient";
import { parseQevalInt, qeval } from "@/lib/qeval";
import type { Params } from "../schemas/params.schema";

async function readInt(name: string): Promise<bigint> {
  return parseQevalInt(await qeval(env.pkgPath, name));
}

function toNumber(v: bigint): number {
  if (v > BigInt(Number.MAX_SAFE_INTEGER)) throw new GnoError("format", "constant out of range");
  return Number(v);
}

/** Reads the constants straight from the package (vm/qeval works on a /p/ constant). */
export async function getParams(): Promise<Params> {
  const [
    minSelfStake,
    minVouch,
    minJobPrice,
    minDisputeDeposit,
    disputeDepositBps,
    disputeWindow,
    defaultDeadline,
    maxDeadline,
    maxBrief,
    maxEvidence,
    maxName,
    maxDesc,
  ] = (await Promise.all(
    [
      "MinSelfStake",
      "MinVouch",
      "MinJobPrice",
      "MinDisputeDeposit",
      "DisputeDepositBps",
      "DisputeWindow",
      "DefaultDeadline",
      "MaxDeadline",
      "MaxBrief",
      "MaxEvidence",
      "MaxName",
      "MaxDesc",
    ].map(readInt),
  )) as [
    bigint,
    bigint,
    bigint,
    bigint,
    bigint,
    bigint,
    bigint,
    bigint,
    bigint,
    bigint,
    bigint,
    bigint,
  ];
  return {
    minSelfStake,
    minVouch,
    minJobPrice,
    minDisputeDeposit,
    disputeDepositBps: toNumber(disputeDepositBps),
    disputeWindow: toNumber(disputeWindow),
    defaultDeadline: toNumber(defaultDeadline),
    maxDeadline: toNumber(maxDeadline),
    maxBrief: toNumber(maxBrief),
    maxEvidence: toNumber(maxEvidence),
    maxName: toNumber(maxName),
    maxDesc: toNumber(maxDesc),
  };
}
