import { clsx, type ClassValue } from "clsx";
import { twMerge } from "tailwind-merge";

export function cn(...inputs: ClassValue[]) {
  return twMerge(clsx(inputs));
}

/**
 * Attributes for a link: one that leaves the landing opens in a new tab; one to a section on the
 * page (#…) stays, and LandingMotion scrolls to it without writing the hash into the address.
 */
export function linkProps(href: string): { target?: "_blank"; rel?: string } {
  return href.startsWith("#") ? {} : { target: "_blank", rel: "noopener noreferrer" };
}
