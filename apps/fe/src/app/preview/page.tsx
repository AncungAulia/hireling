import type { Metadata } from "next";
import { IntroPreview } from "@/modules/landing/intro/IntroPreview";

// A review page for the intro variants. Not linked anywhere and not indexed; remove before release.
export const metadata: Metadata = {
  title: "Hireling: intro preview",
  robots: { index: false, follow: false },
};

export default function PreviewPage() {
  return <IntroPreview />;
}
