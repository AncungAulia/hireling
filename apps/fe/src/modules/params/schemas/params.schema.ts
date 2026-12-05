/** The constants of p/<ns>/hireling that pages show or check against. Amounts are ugnot. */
export type Params = {
  minSelfStake: bigint;
  minVouch: bigint;
  minJobPrice: bigint;
  minDisputeDeposit: bigint;
  /** Basis points: 1000 is 10%. */
  disputeDepositBps: number;
  /** Seconds. */
  disputeWindow: number;
  defaultDeadline: number;
  maxDeadline: number;
  /** Bytes. */
  maxBrief: number;
  maxEvidence: number;
  maxName: number;
  maxDesc: number;
};
