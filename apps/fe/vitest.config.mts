import { defineConfig } from "vitest/config";
import react from "@vitejs/plugin-react";

export default defineConfig({
  plugins: [react()],
  resolve: { tsconfigPaths: true },
  test: {
    environment: "jsdom",
    setupFiles: ["./vitest.setup.ts"],
    include: ["src/**/*.test.{ts,tsx}"],
    // Vitest does not read .env.local; tests mock the api layer, so any valid values work.
    env: {
      NEXT_PUBLIC_GNO_RPC_URL: "http://localhost:26657",
      NEXT_PUBLIC_GNO_CHAIN_ID: "onyx-1",
      NEXT_PUBLIC_HIRELING_REALM: "gno.land/r/g1test/hireling/v1",
      NEXT_PUBLIC_GNOWEB_URL: "https://latest.testnets.gno.land",
    },
  },
});
