"use client";

import { Check, Copy } from "lucide-react";
import { useState } from "react";
import { Button, buttonVariants } from "@/components/ui/button";
import { env } from "@/lib/env";
import { snugUrl } from "@/lib/gnoweb";
import { cn, linkProps } from "@/lib/utils";
import { Container, SectionTitle, SectionFlutes } from "./layout";

// The real import path of the deployed version, so a copied snippet works as it is. The threshold is
// The Snug's (MinScore 50), the example this section links to.
const SNIPPET = `import "${env.realmPath}"

func Post(cur realm, text string) {
    caller := cur.Previous().Address()
    if !hireling.IsTrusted(caller, 50) {
        panic("trust score too low")
    }
}`;

const KEYWORD = /\b(import|func|if|panic)\b/g;

/** Colours the four keywords and the string literals. The code stays plain text. */
function Highlighted({ code }: { code: string }) {
  return code.split("\n").map((line, i) => {
    const parts = line.split(/("[^"]*")/g);
    return (
      <span key={i} className="block min-h-[1.6em]">
        {parts.map((part, j) =>
          part.startsWith('"') ? (
            <span key={j} className="text-[#dce2fa]">
              {part}
            </span>
          ) : (
            part.split(KEYWORD).map((chunk, k) =>
              /^(import|func|if|panic)$/.test(chunk) ? (
                <span key={k} className="text-[#8fa2ff]">
                  {chunk}
                </span>
              ) : (
                chunk
              ),
            )
          ),
        )}
      </span>
    );
  });
}

function CopyButton({ text }: { text: string }) {
  const [state, setState] = useState<"idle" | "copied" | "failed">("idle");
  async function handleCopy() {
    try {
      await navigator.clipboard.writeText(text);
      setState("copied");
    } catch {
      setState("failed");
    }
    setTimeout(() => setState("idle"), 2000);
  }
  const Icon = state === "copied" ? Check : Copy;
  return (
    <Button
      variant="outline"
      size="sm"
      onClick={handleCopy}
      className="glass-solid h-11 rounded-full px-5 text-[0.9375rem] font-semibold text-white light:border-white/20 light:bg-white/10 light:bg-none"
    >
      <Icon aria-hidden />
      <span aria-live="polite">
        {state === "copied" ? "Copied" : state === "failed" ? "Copy failed" : "Copy code"}
      </span>
    </Button>
  );
}

export function IntegrateSnippet() {
  return (
    <section id="integrate" className="relative isolate py-18 md:py-24 xl:py-28">
      <SectionFlutes />
      <Container className="grid gap-10 xl:grid-cols-[440px_680px] xl:items-center xl:justify-between">
        <div className="flex min-w-0 flex-col gap-8">
          <SectionTitle title="One line in any realm.">
            Import Hireling and gate anything on real stake. No ABI, no bridge, no oracle.
          </SectionTitle>
          <a
            href={snugUrl()}
            {...linkProps(snugUrl())}
            className={cn(
              buttonVariants({ variant: "outline", size: "lg" }),
              "self-start text-strong",
            )}
          >
            See the example: The Snug
          </a>
        </div>
        <div data-reveal className="relative min-w-0">
          <span
            className="pointer-events-none absolute -top-8 -right-3 size-14 rounded-full bg-[radial-gradient(circle_at_35%_30%,#8fa2ff,#3d4ef5_55%,#1b2470)] shadow-[0_0_40px_#4a5bff] md:-right-8"
            aria-hidden
            data-parallax="30"
          />
          <div className="relative overflow-hidden rounded-3xl border border-white/12 bg-[#03050f] p-5 shadow-[0_30px_80px_-30px_rgba(34,51,217,0.7)] md:p-8">
            <div className="flex justify-end">
              <CopyButton text={SNIPPET} />
            </div>
            <pre className="mt-6 font-mono text-[0.8125rem] leading-[1.5] [overflow-wrap:anywhere] whitespace-pre-wrap text-[#c7cef5] md:text-[0.9375rem]">
              <code>
                <Highlighted code={SNIPPET} />
              </code>
            </pre>
          </div>
        </div>
      </Container>
    </section>
  );
}
