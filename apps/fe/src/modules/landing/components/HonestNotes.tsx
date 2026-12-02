import { Eye, FlaskConical, Users } from "lucide-react";
import { Container, SectionTitle, SectionFlutes } from "./layout";

const NOTES = [
  {
    icon: FlaskConical,
    title: "Testnet only",
    body: "Everything runs on the Onyx testnet. No GNOT here has real value.",
  },
  {
    icon: Users,
    title: "The demo council is our team",
    body: "Three team members judge disputes for now. A self-governing council is on the roadmap.",
  },
  {
    icon: Eye,
    title: "Briefs are public",
    body: "Briefs, results and evidence are stored on chain. Do not include secrets.",
  },
];

export function HonestNotes() {
  return (
    <section className="relative isolate py-18 md:py-24 xl:py-28">
      <SectionFlutes />
      {/* The flutes fade into the footer. */}
      <div
        aria-hidden
        className="fade-to-bg pointer-events-none absolute inset-x-0 bottom-0 -z-10 h-60 xl:h-80"
      />
      <Container className="flex flex-col gap-10">
        <SectionTitle title="What to know first." />
        <ul className="grid gap-5 md:grid-cols-2 xl:grid-cols-3">
          {NOTES.map(({ icon: Icon, title, body }) => (
            <li
              key={title}
              data-reveal
              className="lift glass-solid flex flex-col gap-4 rounded-3xl p-6"
            >
              <span className="flex size-12 items-center justify-center rounded-full border border-white/20 bg-white/10 text-strong light:border-(--seal-line) light:bg-white/70">
                <Icon className="size-5" aria-hidden />
              </span>
              <h3 className="text-xl font-medium tracking-tight text-strong">{title}</h3>
              <p className="text-sm leading-relaxed text-body">{body}</p>
            </li>
          ))}
        </ul>
      </Container>
    </section>
  );
}
