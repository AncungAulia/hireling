import { clsx, type ClassValue } from "clsx";
import { twMerge } from "tailwind-merge";

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}

/**
 * Attributes for a link: one that leaves the site opens in a new tab. A link inside the site (a
 * section `#…`, or a path `/…` such as `/#lookup` from the 404 page) stays in the same tab.
 */
export function linkProps(href: string): { target?: "_blank"; rel?: string } {
  const internal = href.startsWith("#") || (href.startsWith("/") && !href.startsWith("//"));
  return internal ? {} : { target: "_blank", rel: "noopener noreferrer" };
}
