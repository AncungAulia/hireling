import { Logo } from "@/components/shared/Logo";
import { LICENSE_URL, REPO_URL } from "@/config/site";
import { realmUrl } from "@/lib/gnoweb";
import { Container } from "./layout";
import { linkProps } from "@/lib/utils";

const LINKS = [
  { label: "Source on GitHub", href: REPO_URL },
  { label: "Realm on gnoweb", href: realmUrl() },
  { label: "Licence", href: LICENSE_URL },
];

export function SiteFooter() {
  return (
    <footer className="bg-background py-12 text-body md:py-16">
      <Container>
        <div className="flex flex-col gap-8 md:flex-row md:items-start md:justify-between">
          <div className="flex flex-col gap-3">
            <Logo className="text-strong" />
            <p className="max-w-[60ch] text-sm">
              Deposit-backed trust for Gno.land. Built for the Gnome Tavern Hackathon.
            </p>
          </div>
          <nav aria-label="Footer" className="flex flex-col gap-1 text-sm md:flex-row md:gap-8">
            {LINKS.map((link) => (
              <a
                key={link.label}
                href={link.href}
                {...linkProps(link.href)}
                className="flex min-h-11 items-center text-strong hover:underline"
              >
                {link.label}
              </a>
            ))}
          </nav>
        </div>
        <hr className="my-8 border-line" />
        <p className="text-xs text-subtle">
          Testnet only. The Guild Treasury has no withdrawal function.
        </p>
      </Container>
    </footer>
  );
}
