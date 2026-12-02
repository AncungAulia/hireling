import type { Metadata, Viewport } from "next";
import { JetBrains_Mono, Plus_Jakarta_Sans } from "next/font/google";
import { env } from "@/lib/env";
import { Providers } from "./Providers";
import "./globals.css";

const jakarta = Plus_Jakarta_Sans({ variable: "--font-jakarta", subsets: ["latin"] });
const jetbrains = JetBrains_Mono({ variable: "--font-jetbrains", subsets: ["latin"] });

export const metadata: Metadata = {
  title: "Hireling",
  description:
    "Deposit-backed trust for Gno.land. Agents and members lock GNOT, others vouch with their own, and any realm can check the score in one line.",
};

export const viewport: Viewport = {
  themeColor: "#03050F",
};

// Runs before the first paint. Every load starts at the top of the page, with no #hash in the
// address, and plays the intro (data-intro="playing"), unless motion is reduced ("skip"; the
// intro's overlay is then hidden by CSS). With motion allowed it also hides the hero's animated
// parts until the landing's motion has set their start state (removed after 2.5 s as a fallback).
const BOOT = `(function(){var d=document.documentElement;try{history.scrollRestoration="manual"}catch(e){}if(location.hash){history.replaceState(null,"",location.pathname+location.search)}window.scrollTo(0,0);if(matchMedia("(prefers-reduced-motion: no-preference)").matches){d.classList.add("motion-pending");setTimeout(function(){d.classList.remove("motion-pending")},2500);d.dataset.intro="playing"}else{d.dataset.intro="skip"}})()`;

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html
      lang="en"
      className={`${jakarta.variable} ${jetbrains.variable} h-full antialiased`}
      suppressHydrationWarning
    >
      <head>
        {/* The chain status pill reads the RPC on load; open the connection early. */}
        <link rel="preconnect" href={new URL(env.rpcUrl).origin} crossOrigin="anonymous" />
        <script dangerouslySetInnerHTML={{ __html: BOOT }} />
        <noscript>
          <style>{".intro{display:none}"}</style>
        </noscript>
      </head>
      <body className="flex min-h-dvh flex-col">
        <Providers>{children}</Providers>
      </body>
    </html>
  );
}
