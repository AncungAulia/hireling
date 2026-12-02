"use client";

import type { ReactNode } from "react";
import { ThemeProvider } from "next-themes";

// Dark is the default theme. The design tokens switch on [data-theme="light"] (design/tokens.css).
export function Providers({ children }: { children: ReactNode }) {
  return (
    <ThemeProvider
      attribute="data-theme"
      defaultTheme="dark"
      themes={["dark", "light"]}
      enableSystem={false}
    >
      {children}
    </ThemeProvider>
  );
}
