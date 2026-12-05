import { QueryClient, isServer } from "@tanstack/react-query";
import { GnoError } from "./gnoClient";

function makeQueryClient() {
  return new QueryClient({
    defaultOptions: {
      queries: {
        // Retry a network failure once. A panic or a bad format will not fix itself.
        retry: (failureCount, error) =>
          error instanceof GnoError && error.kind === "network" && failureCount < 1,
      },
    },
  });
}

let browserQueryClient: QueryClient | undefined;

/** A new client for each server render; one shared client in the browser. */
export function getQueryClient() {
  if (isServer) return makeQueryClient();
  browserQueryClient ??= makeQueryClient();
  return browserQueryClient;
}
