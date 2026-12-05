import type { NextConfig } from "next";

const nextConfig: NextConfig = {
  // The site is static: no server, no backend (apps/fe/CLAUDE.md).
  output: "export",
  images: { unoptimized: true },
  turbopack: {
    rules: {
      "*.css": {
        loaders: ["@tailwindcss/turbopack"],
        as: "*.css",
      },
    },
  },
};

export default nextConfig;
