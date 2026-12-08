// Links to the realm pages on gnoweb, built from env. There is no domain of our own.
import { env } from "@/lib/env";

const GNO_LAND = "gno.land";

/** A gnoweb URL for a realm path, with an optional Render path: realm:agent/g1... */
function gnowebLink(realmPath: string, renderPath = ""): string {
  const path = realmPath.startsWith(GNO_LAND) ? realmPath.slice(GNO_LAND.length) : `/${realmPath}`;
  return `${env.gnowebUrl}${path}${renderPath ? `:${renderPath}` : ""}`;
}

/** The realm home page (Render path ""), or another Render route such as "agent/g1..." or "council". */
export function realmUrl(renderPath = ""): string {
  return gnowebLink(env.realmPath, renderPath);
}

export function agentUrl(addr: string): string {
  return realmUrl(`agent/${addr}`);
}

/** The demo consumer realm next to the main one: gno.land/r/<ns>/tavernboard/<same version>. */
export function tavernboardUrl(): string {
  const match = /^(gno\.land\/r\/[^/]+)\/hireling(\/.*)?$/.exec(env.realmPath);
  if (!match) return realmUrl();
  return gnowebLink(`${match[1]}/tavernboard${match[2] ?? ""}`);
}
