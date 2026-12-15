import { GnoJSONRPCProvider, GnoWallet, MsgCall, decodeTxMessages, fundsToCoins } from "@gnolang/gno-js-client";
import {
  TransactionEndpoint,
  Tx as TxCodec,
  extractSimulateFromResponse,
  type ABCIResponse,
  type AbciQueryParams,
  type Tx,
} from "@gnolang/tm2-js-client";
import type { HirelingChain, Job } from "./chain";
import { parseIdList, parseJob, parseProfile, parseQevalInt, parseQevalString, type ProfileInfo } from "./qeval";

export interface TxFee {
  gas_wanted: bigint;
  gas_fee: string;
}

/** The node's minimum gas price: `amount` of `denom` per `gas` units. */
export interface GasPrice {
  amount: number;
  denom: string;
  gas: number;
}

/** The read side of gno-js-client's provider that the adapter uses. */
export interface ChainProvider {
  evaluateExpression(packagePath: string, expression: string): Promise<string>;
  getFileContent(packagePath: string): Promise<string>;
  /** `auth/gasprice` ABCI query; null when the node has no minimum price. */
  getGasPrice(): Promise<GasPrice | null>;
  /** `bank/balances/<address>` ABCI query, one denom. */
  getBalance(address: string, denomination?: string): Promise<number>;
}

/** The write side of gno-js-client's wallet that the adapter uses. */
export interface ChainWallet {
  getAddress(): Promise<string>;
  callMethod(
    path: string,
    method: string,
    args: string[] | null,
    endpoint: string,
    funds?: Map<string, number>,
    maxDeposit?: Map<string, number>,
    fee?: TxFee,
  ): Promise<{ hash: string }>;
  /**
   * Dry run of the same call (`.app/simulate`): resolves with the gas it would use, rejects with the
   * realm's error. gno-js-client's `callMethod` does not simulate, so `connect` adds this.
   */
  simulate?(
    path: string,
    method: string,
    args: string[] | null,
    maxDeposit: Map<string, number>,
    fee: TxFee,
  ): Promise<bigint>;
}

/** Gas, fee and storage-deposit policy. All amounts are ugnot except gas. */
export interface TxPolicy {
  /** Gas limit of every tx. Ancung measured up to 10.2M for AcceptJob and Deliver on a local chain. */
  gasWanted: bigint;
  /** Added on top of the fee computed from the node's gas price, in percent. */
  gasFeeMarginPct: number;
  /** Hard maximum of the gas fee. A computed fee above it is not sent. */
  gasFeeMaxUgnot: bigint;
  /** `maxDeposit` of AcceptJob. Needed 205,800 ugnot on Onyx on 15 Dec (#147); see DEFAULT_ACCEPT_MAX_DEPOSIT_UGNOT. */
  acceptMaxDepositUgnot: bigint;
  /** `maxDeposit` of Deliver (a 4 KB result needs about 204,000 ugnot or more); see DEFAULT_DELIVER_MAX_DEPOSIT_UGNOT. */
  deliverMaxDepositUgnot: bigint;
  /** Dry-run every call before sending it. */
  simulate: boolean;
}

/** Storage deposit caps (ugnot). The deposit grows with the data a tx stores; AcceptJob needed 205,800 on Onyx on 15 Dec (#147). Same values on mainnet. */
export const DEFAULT_ACCEPT_MAX_DEPOSIT_UGNOT = 400_000n;
export const DEFAULT_DELIVER_MAX_DEPOSIT_UGNOT = 600_000n;

export const DEFAULT_TX_POLICY: TxPolicy = {
  gasWanted: 15_000_000n,
  gasFeeMarginPct: 50,
  gasFeeMaxUgnot: 100_000n,
  acceptMaxDepositUgnot: DEFAULT_ACCEPT_MAX_DEPOSIT_UGNOT,
  deliverMaxDepositUgnot: DEFAULT_DELIVER_MAX_DEPOSIT_UGNOT,
  simulate: true,
};

const COMMIT = TransactionEndpoint.BROADCAST_TX_COMMIT;
const BECH32 = /^g1[a-z0-9]{38}$/;
// Onyx on 1 Dec 2026: 1 ugnot per 1000 gas. Used only when the node price cannot be read.
const FALLBACK_PRICE: GasPrice = { amount: 1, denom: "ugnot", gas: 1000 };
// requiredBalance adds this on top of fees and deposits.
const BALANCE_MARGIN_PCT = 25n;

const ceilDiv = (a: bigint, b: bigint): bigint => (a + b - 1n) / b;

/**
 * Dry run of a signed tx on `.app/simulate`, with the raw tx bytes as the query data. Resolves with
 * the gas used; rejects with `simulate: <log>` (the log holds the realm's `hireling: …` panic).
 * Not `provider.estimateGas`: tm2-js-client 3.3.0 sends the base64 text of the tx there, and the
 * node answers "unable to decode tx" (#94, checked on a local gnodev, v1.8.0-rc.1, 8 Dec 2026).
 */
export async function simulateTx(
  query: (params: AbciQueryParams) => Promise<ABCIResponse>,
  signed: Tx,
  extract: (res: ABCIResponse) => ReturnType<typeof extractSimulateFromResponse> = extractSimulateFromResponse,
): Promise<bigint> {
  const res = await query({ path: ".app/simulate", data: TxCodec.encode(signed).finish(), height: 0, prove: false });
  const sim = extract(res);
  const error = sim.response_base?.error?.type_url;
  if (error) throw new Error(`simulate: ${sim.response_base?.log || error}`);
  return BigInt(sim.gas_used);
}

/** Realm path to the package that holds its constants: gno.land/r/ns/x to gno.land/p/ns/x. A /v1 suffix is kept. */
export function pPackagePath(realm: string): string {
  if (!realm.startsWith("gno.land/r/")) throw new Error("chain: realm path must start with gno.land/r/");
  return `gno.land/p/${realm.slice("gno.land/r/".length)}`;
}

export interface ChainLimits {
  maxResultBytes: number;
  acceptWindowS: number;
}

export class GnoChain implements HirelingChain {
  private readonly provider: ChainProvider;
  private readonly wallet: ChainWallet;
  private readonly realm: string;
  private readonly mnemonic: string;
  private readonly clock: () => number;
  private readonly tx: TxPolicy;

  constructor(opts: {
    provider: ChainProvider;
    wallet: ChainWallet;
    realm: string;
    mnemonic: string;
    now?: () => number;
    tx?: Partial<TxPolicy>;
  }) {
    this.provider = opts.provider;
    this.wallet = opts.wallet;
    this.realm = opts.realm;
    this.mnemonic = opts.mnemonic;
    this.clock = opts.now ?? (() => Math.floor(Date.now() / 1000));
    this.tx = { ...DEFAULT_TX_POLICY, ...opts.tx };
  }

  /** Not proven yet: live run on Onyx (the realm is not deployed). */
  static async connect(cfg: {
    rpcUrl: string;
    chainId: string;
    realm: string;
    mnemonic: string;
    tx?: Partial<TxPolicy>;
  }): Promise<GnoChain> {
    const provider = await GnoJSONRPCProvider.create(cfg.rpcUrl);
    const gnoWallet = await GnoWallet.fromMnemonic(cfg.mnemonic);
    gnoWallet.connect(provider);
    const network = (await provider.getStatus()).node_info.network;
    if (network !== cfg.chainId) throw new Error("chain: GNO_CHAIN_ID does not match the node");
    const wallet: ChainWallet = {
      getAddress: () => gnoWallet.getAddress(),
      async callMethod(path, method, args, _endpoint, funds, maxDeposit, fee) {
        const res = await gnoWallet.callMethod(path, method, args, COMMIT, funds, maxDeposit, fee);
        return { hash: res.hash };
      },
      // callMethod signs and broadcasts at once, so the dry run builds the same MsgCall and asks
      // the node to simulate it (`.app/simulate`, provider.estimateGas). Not proven yet on Onyx.
      async simulate(path, method, args, maxDeposit, fee) {
        const msg = {
          caller: await gnoWallet.getAddress(),
          send: "",
          max_deposit: fundsToCoins(maxDeposit),
          pkg_path: path,
          func: method,
          args: args ?? [],
        };
        const tx: Tx = {
          messages: [{ type_url: "/vm.m_call", value: MsgCall.encode(msg).finish() }],
          fee,
          memo: "",
          signatures: [],
        };
        const signed = await gnoWallet.signTransaction(tx, decodeTxMessages);
        return simulateTx((p) => provider.abciQuery(p), signed);
      },
    };
    return new GnoChain({ provider, wallet, realm: cfg.realm, mnemonic: cfg.mnemonic, tx: cfg.tx });
  }

  now(): number {
    return this.clock();
  }

  agentAddress(): Promise<string> {
    return this.wallet.getAddress();
  }

  async openJobIds(agent: string): Promise<bigint[]> {
    this.checkAddress(agent);
    const raw = await this.provider.evaluateExpression(this.realm, `OpenJobIDs("${agent}")`);
    return parseIdList(parseQevalString(raw));
  }

  async job(id: bigint): Promise<Job> {
    const raw = await this.provider.evaluateExpression(this.realm, `JobJSON(${id})`);
    return parseJob(parseQevalString(raw));
  }

  async profile(agent: string): Promise<ProfileInfo> {
    this.checkAddress(agent);
    const raw = await this.provider.evaluateExpression(this.realm, `ProfileJSON("${agent}")`);
    return parseProfile(parseQevalString(raw));
  }

  async balance(address: string): Promise<bigint> {
    this.checkAddress(address);
    return BigInt(await this.provider.getBalance(address, "ugnot"));
  }

  /** Fees and max deposits of one AcceptJob and one Deliver, plus 25%. Refunds are not counted. */
  async requiredBalance(): Promise<bigint> {
    const fee = await this.gasFee();
    const sum = 2n * fee + this.tx.acceptMaxDepositUgnot + this.tx.deliverMaxDepositUgnot;
    return sum + (sum * BALANCE_MARGIN_PCT) / 100n;
  }

  /** MaxResult and AcceptWindow from the p package. */
  async limits(): Promise<ChainLimits> {
    const p = pPackagePath(this.realm);
    const maxResultBytes = parseQevalInt(await this.provider.evaluateExpression(p, "MaxResult"));
    const acceptWindowS = parseQevalInt(await this.provider.evaluateExpression(p, "AcceptWindow"));
    return { maxResultBytes, acceptWindowS };
  }

  /** `vm/qfile`, for fetchSource. */
  qfile(data: string): Promise<string> {
    return this.provider.getFileContent(data);
  }

  async acceptJob(id: bigint): Promise<string> {
    return this.send("AcceptJob", [String(id)], this.tx.acceptMaxDepositUgnot);
  }

  async deliver(id: bigint, result: string): Promise<string> {
    return this.send("Deliver", [String(id), result], this.tx.deliverMaxDepositUgnot);
  }

  // The address is spliced into a Gno expression: only plain bech32 may pass.
  private checkAddress(a: string): void {
    if (!BECH32.test(a)) throw new Error("chain: bad address");
  }

  /**
   * Gas fee in ugnot: the node's minimum price for `gasWanted`, plus the margin. Reads `auth/gasprice`;
   * if that fails or the node has no price, uses 1 ugnot per 1000 gas. A fee above the hard maximum throws.
   */
  private async gasFee(): Promise<bigint> {
    let price = FALLBACK_PRICE;
    try {
      const p = await this.provider.getGasPrice();
      if (p) price = p;
    } catch {
      // Unreadable price: the fallback is used (documented in engine/CLAUDE.md).
    }
    if (price.denom !== "ugnot") throw new Error("chain: gas price is not in ugnot");
    const base = ceilDiv(this.tx.gasWanted * BigInt(price.amount), BigInt(price.gas));
    const fee = ceilDiv(base * BigInt(100 + this.tx.gasFeeMarginPct), 100n);
    if (fee > this.tx.gasFeeMaxUgnot) {
      throw new Error(`chain: gas fee ${fee} ugnot is above GAS_FEE_MAX_UGNOT (${this.tx.gasFeeMaxUgnot})`);
    }
    return fee;
  }

  // Resolves after the tx is committed in a block; throws a sanitized error otherwise.
  // A thrown error does not prove the tx was not committed: the runner re-reads the job before a retry.
  private async send(method: string, args: string[], maxDepositUgnot: bigint): Promise<string> {
    try {
      const fee: TxFee = { gas_wanted: this.tx.gasWanted, gas_fee: `${await this.gasFee()}ugnot` };
      const maxDeposit = new Map([["ugnot", Number(maxDepositUgnot)]]);
      // A failed tx can cost the whole fee once it is in a block, so a dry run comes first.
      if (this.tx.simulate && this.wallet.simulate) {
        const used = await this.wallet.simulate(this.realm, method, args, maxDeposit, fee);
        if (used > this.tx.gasWanted) throw new Error(`${method} needs ${used} gas, above GAS_WANTED (${this.tx.gasWanted})`);
      }
      const res = await this.wallet.callMethod(this.realm, method, args, COMMIT, undefined, maxDeposit, fee);
      return res.hash;
    } catch (err) {
      const raw = this.redact(err instanceof Error ? err.message : String(err));
      const reason = /hireling: [^\n"\\]{0,200}/.exec(raw)?.[0];
      if (reason) throw new Error(`chain: ${method} failed: ${reason.trim()}`);
      // Chain text: keeper.go:2529 at gno fc79041 (Onyx): "not enough deposit to cover the storage usage: requires 205800ugnot for ...".
      const need = /not enough deposit to cover the storage usage: requires (\d+)ugnot/.exec(raw)?.[1];
      const capVar = method === "AcceptJob" ? "ACCEPT_MAX_DEPOSIT_UGNOT" : method === "Deliver" ? "DELIVER_MAX_DEPOSIT_UGNOT" : undefined;
      if (need && capVar) {
        throw new Error(`chain: ${method} failed: storage deposit ${need} ugnot is above the cap ${maxDepositUgnot} ugnot; raise ${capVar}`);
      }
      throw new Error(`chain: ${method} failed: ${raw.replace(/\s+/g, " ").slice(0, 200)}`);
    }
  }

  // Error text may echo the request: strip the mnemonic and any long encoded blob (a signed tx).
  private redact(s: string): string {
    return s.split(this.mnemonic).join("[redacted]").replace(/[A-Za-z0-9+/=]{80,}/g, "[data]");
  }
}
