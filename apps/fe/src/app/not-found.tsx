import type { Metadata } from "next";
import { NotFound } from "@/modules/landing";

export const metadata: Metadata = {
  title: "Page not found",
  robots: { index: false, follow: true },
};

/** The static export writes this to out/404.html. */
export default function NotFoundPage() {
  return <NotFound />;
}
