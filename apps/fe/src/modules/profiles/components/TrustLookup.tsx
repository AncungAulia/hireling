"use client";

import { zodResolver } from "@hookform/resolvers/zod";
import { CircleAlert, LoaderCircle } from "lucide-react";
import { usePathname, useRouter, useSearchParams } from "next/navigation";
import { useEffect } from "react";
import { useForm } from "react-hook-form";
import { z } from "zod";
import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import { Label } from "@/components/ui/label";
import { isGnoAddress } from "@/lib/schemas";
import { useProfile } from "../api/useProfile";
import { TrustResult, type TrustResultState } from "./TrustResult";

const ADDRESS_ERROR = "Enter a valid g1 address, 40 characters.";
const lookupSchema = z.object({
  address: z.string().trim().refine(isGnoAddress, ADDRESS_ERROR),
});
type LookupValues = z.input<typeof lookupSchema>;

/**
 * Looks one address up on the chain. The address lives in the URL (?addr=g1...), so a lookup can
 * be shared. Nothing is cached: every lookup reads the chain.
 * `demoAgent` adds "Try a demo agent", which fills in that address and checks it (#99); without one
 * the button is not shown, so no made-up address is ever offered.
 */
export function TrustLookup({ demoAgent = null }: { demoAgent?: string | null }) {
  const params = useSearchParams();
  const router = useRouter();
  const pathname = usePathname();
  const addrParam = params.get("addr") ?? "";
  const activeAddr = isGnoAddress(addrParam) ? addrParam : null;

  const form = useForm<LookupValues, unknown, z.output<typeof lookupSchema>>({
    resolver: zodResolver(lookupSchema),
    mode: "onTouched",
    defaultValues: { address: addrParam },
  });
  const query = useProfile(activeAddr);

  // A link or the back button changes the URL: show it in the field, with its error if it is bad.
  useEffect(() => {
    if (addrParam) form.setValue("address", addrParam, { shouldValidate: true });
  }, [addrParam, form]);

  function handleSubmit({ address }: { address: string }) {
    if (address === activeAddr) {
      void query.refetch();
      return;
    }
    router.replace(`${pathname}?addr=${address}`, { scroll: false });
  }

  function handleDemo(address: string) {
    // Validating clears an error left by what was typed before.
    form.setValue("address", address, { shouldValidate: true });
    handleSubmit({ address });
  }

  const error = form.formState.errors.address?.message;
  const isChecking = activeAddr !== null && query.isFetching;

  let state: TrustResultState = { kind: "idle" };
  if (activeAddr !== null) {
    if (isChecking) state = { kind: "loading" };
    else if (query.isError) state = { kind: "error", onRetry: () => void query.refetch() };
    else if (query.isSuccess) {
      state = query.data ? { kind: "found", profile: query.data } : { kind: "none" };
    }
  }

  return (
    <div className="flex w-full flex-1 flex-col gap-4">
      <form onSubmit={form.handleSubmit(handleSubmit)} noValidate className="flex flex-col gap-2">
        <Label htmlFor="trust-address" className="text-sm font-medium text-strong">
          Address
        </Label>
        <div className="flex flex-col gap-3 sm:flex-row">
          <Input
            id="trust-address"
            autoComplete="off"
            spellCheck={false}
            placeholder="g1…"
            aria-invalid={error ? true : undefined}
            aria-describedby="trust-address-help"
            className="h-13 rounded-2xl border-white/60 bg-linear-to-b from-[#f7f8fc] to-[#dcdfeb] px-5 font-mono text-sm text-[#0b1033] shadow-sm placeholder:text-[#4a5275] aria-invalid:border-danger aria-invalid:ring-2 aria-invalid:ring-danger/40 sm:flex-1 md:text-sm"
            {...form.register("address")}
          />
          <Button type="submit" size="lg" disabled={isChecking} className="sm:min-w-40">
            {isChecking ? (
              <>
                <LoaderCircle className="animate-spin" aria-hidden />
                Checking…
              </>
            ) : (
              "Check score"
            )}
          </Button>
        </div>
        <div className="flex flex-col gap-3 sm:flex-row sm:items-start sm:justify-between">
          {error ? (
            <p
              id="trust-address-help"
              role="alert"
              className="flex items-center gap-1.5 pt-1 text-xs text-danger"
            >
              <CircleAlert className="size-3.5" aria-hidden />
              {error}
            </p>
          ) : (
            <p id="trust-address-help" className="pt-1 text-xs text-subtle">
              A g1 address, 40 characters.
            </p>
          )}
          {demoAgent ? (
            <Button
              type="button"
              variant="outline"
              disabled={isChecking}
              onClick={() => handleDemo(demoAgent)}
              className="h-11 shrink-0 rounded-full px-5 text-[0.9375rem] sm:min-w-40"
            >
              Try a demo agent
            </Button>
          ) : null}
        </div>
      </form>
      <div aria-live="polite" className="flex flex-1 flex-col">
        <TrustResult state={state} />
      </div>
    </div>
  );
}
