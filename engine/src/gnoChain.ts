import { GnoJSONRPCProvider, GnoWallet } from "@gnolang/gno-js-client";
import { TransactionEndpoint } from "@gnolang/tm2-js-client";
import type { HirelingChain, Job } from "./chain";
import { parseIdList, parseJob, parseQevalInt, parseQevalString } from "./qeval";

/** The read side of gno-js-client's provider that the adapter uses. */
export interface ChainProvider {
  evaluateExpression(packagePath: string, expression: string): Promise<string>;
  getFileContent(packagePath: string): Promise<string>;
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
    fee?: { gas_wanted: bigint; gas_fee: string },
  ): Promise<{ hash: string }>;
}

const COMMIT = TransactionEndpoint.BROADCAST_TX_COMMIT;
// gno-js-client defaults to 60000 gas, too little for a 4 KB result. Not proven on Onyx yet.
const TX_FEE = { gas_wanted: 3_000_000n, gas_fee: "1000000ugnot" };
const BECH32 = /^g1[a-z0-9]{38}$/;
const BACKOFF_BASE_S = 30;
const BACKOFF_MAX_S = 600;

/** Realm path to the package that holds its constants: gno.land/r/ns/x to gno.land/p/ns/x. */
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
  // Per-job backoff after a Deliver panic: the same tx would panic again and burn gas.
  private readonly backoff = new Map<bigint, { until: number; delayS: number }>();

  constructor(opts: {
    provider: ChainProvider;
    wallet: ChainWallet;
    realm: string;
    mnemonic: string;
    now?: () => number;
  }) {
    this.provider = opts.provider;
    this.wallet = opts.wallet;
    this.realm = opts.realm;
    this.mnemonic = opts.mnemonic;
    this.clock = opts.now ?? (() => Math.floor(Date.now() / 1000));
  }

  /** Not proven yet: live run on Onyx (the realm is not deployed). */
  static async connect(cfg: { rpcUrl: string; chainId: string; realm: string; mnemonic: string }): Promise<GnoChain> {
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
    };
    return new GnoChain({ provider, wallet, realm: cfg.realm, mnemonic: cfg.mnemonic });
  }

  now(): number {
    return this.clock();
  }

  agentAddress(): Promise<string> {
    return this.wallet.getAddress();
  }

  async openJobIds(agent: string): Promise<bigint[]> {
    // The address is spliced into a Gno expression: only plain bech32 may pass.
    if (!BECH32.test(agent)) throw new Error("chain: bad address");
    const raw = await this.provider.evaluateExpression(this.realm, `OpenJobIDs("${agent}")`);
    return parseIdList(parseQevalString(raw));
  }

  async job(id: bigint): Promise<Job> {
    const raw = await this.provider.evaluateExpression(this.realm, `JobJSON(${id})`);
    return parseJob(parseQevalString(raw));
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
    return this.send("AcceptJob", [String(id)]);
  }

  async deliver(id: bigint, result: string): Promise<string> {
    const b = this.backoff.get(id);
    if (b && this.now() < b.until) {
      throw new Error(`chain: Deliver for job ${id} is backing off after a panic`);
    }
    try {
      const hash = await this.send("Deliver", [String(id), result]);
      this.backoff.delete(id);
      return hash;
    } catch (err) {
      if (err instanceof PanicError) {
        const delayS = Math.min((b?.delayS ?? BACKOFF_BASE_S / 2) * 2, BACKOFF_MAX_S);
        this.backoff.set(id, { until: this.now() + delayS, delayS });
      }
      throw err;
    }
  }

  // Resolves after the tx is committed in a block; throws a sanitized error otherwise.
  private async send(method: string, args: string[]): Promise<string> {
    try {
      const res = await this.wallet.callMethod(this.realm, method, args, COMMIT, undefined, undefined, TX_FEE);
      return res.hash;
    } catch (err) {
      const raw = this.redact(err instanceof Error ? err.message : String(err));
      const reason = /hireling: [^\n"\\]{0,200}/.exec(raw)?.[0];
      if (reason) throw new PanicError(`chain: ${method} failed: ${reason.trim()}`);
      throw new Error(`chain: ${method} failed: ${raw.replace(/\s+/g, " ").slice(0, 200)}`);
    }
  }

  // Error text may echo the request: strip the mnemonic and any long encoded blob (a signed tx).
  private redact(s: string): string {
    return s.split(this.mnemonic).join("[redacted]").replace(/[A-Za-z0-9+/=]{80,}/g, "[data]");
  }
}

// A realm panic: retrying the same tx will fail the same way.
class PanicError extends Error {}
