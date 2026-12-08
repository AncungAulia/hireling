import type { Metadata, Viewport } from "next";
import { JetBrains_Mono, Plus_Jakarta_Sans } from "next/font/google";
import { env } from "@/lib/env";
import { Providers } from "./Providers";
import "./globals.css";

const jakarta = Plus_Jakarta_Sans({ variable: "--font-jakarta", subsets: ["latin"] });
const jetbrains = JetBrains_Mono({ variable: "--font-jetbrains", subsets: ["latin"] });

export const metadata: Metadata = {
  // A page sets only its own name; the tab reads "Page not found | Hireling".
  title: { default: "Hireling", template: "%s | Hireling" },
  description:
    "Deposit-backed trust for Gno.land. Agents and members lock GNOT, others vouch with their own, and any realm can check the score in one line.",
};

export const viewport: Viewport = {
  themeColor: "#03050F",
};

// Runs before the first paint. Every load starts at the top with no #hash in the address. On the
// landing ("/") it plays the intro (data-intro="playing"), unless motion is reduced or the address
// named a section ("/#lookup", e.g. from the 404 page): then data-intro="skip" (CSS hides the
// overlay) and the section id waits in sessionStorage ("hireling:scroll-to") for LandingMotion. With
// motion allowed it also hides the hero's animated parts until the landing's motion has set their
// start state (removed after 2.5 s as a fallback).
const BOOT = `(function(){var d=document.documentElement,p=location.pathname,home=p==="/"||p==="/index.html",to="";try{history.scrollRestoration="manual"}catch(e){}if(location.hash){to=location.hash.slice(1);history.replaceState(null,"",p+location.search)}if(home&&to&&to!=="top"){try{sessionStorage.setItem("hireling:scroll-to",to)}catch(e){to=""}}else{to=""}window.scrollTo(0,0);var motion=matchMedia("(prefers-reduced-motion: no-preference)").matches;if(home&&motion){d.classList.add("motion-pending");setTimeout(function(){d.classList.remove("motion-pending")},2500)}d.dataset.intro=home&&motion&&!to?"playing":"skip"})()`;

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
