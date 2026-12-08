// The only place that reads process.env. A missing or malformed value stops the app instead of
// falling back to a guess.
import { z } from "zod";

const envSchema = z.object({
  NEXT_PUBLIC_GNO_RPC_URL: z.url(),
  NEXT_PUBLIC_GNO_CHAIN_ID: z.string().min(1),
  NEXT_PUBLIC_HIRELING_REALM: z
    .string()
    .regex(/^gno\.land\/r\/[^/\s]+\/\S+$/, "must look like gno.land/r/<ns>/hireling/v1"),
  NEXT_PUBLIC_GNOWEB_URL: z.url(),
});

export type AppEnv = {
  rpcUrl: string;
  chainId: string;
  /** Realm path, for example gno.land/r/<ns>/hireling/v1. */
  realmPath: string;
  /** The package that holds the constants: the realm path with /r/ replaced by /p/. */
  pkgPath: string;
  /** gnoweb base URL without a trailing slash. */
  gnowebUrl: string;
};

export function parseEnv(source: Record<string, string | undefined>): AppEnv {
  const parsed = envSchema.parse({
    NEXT_PUBLIC_GNO_RPC_URL: source.NEXT_PUBLIC_GNO_RPC_URL,
    NEXT_PUBLIC_GNO_CHAIN_ID: source.NEXT_PUBLIC_GNO_CHAIN_ID,
    NEXT_PUBLIC_HIRELING_REALM: source.NEXT_PUBLIC_HIRELING_REALM,
    NEXT_PUBLIC_GNOWEB_URL: source.NEXT_PUBLIC_GNOWEB_URL,
  });
  return {
    rpcUrl: parsed.NEXT_PUBLIC_GNO_RPC_URL,
    chainId: parsed.NEXT_PUBLIC_GNO_CHAIN_ID,
    realmPath: parsed.NEXT_PUBLIC_HIRELING_REALM,
    pkgPath: parsed.NEXT_PUBLIC_HIRELING_REALM.replace("/r/", "/p/"),
    gnowebUrl: parsed.NEXT_PUBLIC_GNOWEB_URL.replace(/\/+$/, ""),
  };
}

// Each variable is referenced literally so Next.js can inline NEXT_PUBLIC_* values in the bundle.
export const env: AppEnv = parseEnv({
  NEXT_PUBLIC_GNO_RPC_URL: process.env.NEXT_PUBLIC_GNO_RPC_URL,
  NEXT_PUBLIC_GNO_CHAIN_ID: process.env.NEXT_PUBLIC_GNO_CHAIN_ID,
  NEXT_PUBLIC_HIRELING_REALM: process.env.NEXT_PUBLIC_HIRELING_REALM,
  NEXT_PUBLIC_GNOWEB_URL: process.env.NEXT_PUBLIC_GNOWEB_URL,
});
