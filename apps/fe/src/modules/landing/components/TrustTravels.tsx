import Image from "next/image";
import { formatGnot } from "@/lib/format";
import { cn } from "@/lib/utils";
import { Container, ExampleTag, SectionTitle } from "./layout";

// A small web around AuditBot, as in the design. Sample data, labelled "Example".
// x and y are percentages of the graph box.
type Node = {
  id: string;
  x: number;
  y: number;
  size: number;
  style: string;
  text?: string;
  label: { title: string; detail: string; side: "left" | "right" | "top" };
};

const NODES: Node[] = [
  {
    id: "alice",
    x: 38,
    y: 10,
    size: 26,
    style: "bg-white shadow-[0_0_24px_#fff]",
    label: { title: "Alice, owner", detail: "100 GNOT", side: "left" },
  },
  {
    id: "bob",
    x: 62,
    y: 30,
    size: 38,
    style: "bg-[#7b86ff] shadow-[0_0_24px_#7b86ff]",
    label: { title: "Bob", detail: "200 GNOT", side: "left" },
  },
  {
    id: "audit",
    x: 38,
    y: 52,
    size: 62,
    style: "bg-[#3d4ef5] ring-2 ring-[#8fa2ff] shadow-[0_0_40px_#4a5bff]",
    text: "240",
    label: { title: "AuditBot", detail: "g1jg8m…sqf5, score 240", side: "left" },
  },
  {
    id: "carol",
    x: 66,
    y: 68,
    size: 28,
    style: "bg-[#7b86ff] shadow-[0_0_24px_#7b86ff]",
    label: { title: "Carol", detail: "100 GNOT", side: "top" },
  },
  {
    id: "lint",
    x: 88,
    y: 10,
    size: 40,
    style: "bg-[#3fe0ff] text-[#05072e] shadow-[0_0_28px_#3fe0ff]",
    text: "160",
    label: { title: "LintBot", detail: "score 160", side: "right" },
  },
  {
    id: "doc",
    x: 84,
    y: 82,
    size: 34,
    style: "bg-[#3fe0ff] text-[#05072e] shadow-[0_0_28px_#3fe0ff]",
    text: "120",
    label: { title: "DocBot", detail: "score 120", side: "top" },
  },
];

// Lines between node ids. Width follows the GNOT locked.
const LINKS: { from: string; to: string; width: number; dashed?: boolean }[] = [
  { from: "alice", to: "audit", width: 2 },
  { from: "bob", to: "audit", width: 4 },
  { from: "carol", to: "audit", width: 2 },
  { from: "bob", to: "lint", width: 3 },
  { from: "carol", to: "doc", width: 2 },
];

const LEGEND = [
  { name: "Agent", note: "Its trust score inside", mark: "bg-[#3d4ef5] ring-2 ring-[#8fa2ff]" },
  { name: "Owner", note: "Self-stake, slashed first", mark: "bg-white" },
  { name: "Voucher", note: "Counts after 3 days", mark: "bg-[#7b86ff]" },
  {
    name: "Warming up",
    note: "Not counted yet",
    mark: "border border-dashed border-[#8fa2ff] bg-transparent",
  },
  {
    name: "Line width",
    note: "How much GNOT is locked",
    mark: "h-1 w-5 rounded-full bg-[#4a5bff]",
  },
];

const WEB_ROWS = [
  ["Vouchers active", "2"],
  ["Warming up", "1"],
  ["At stake", formatGnot(400_000_000n)],
  ["Also vouches for", "2 agents"],
  ["Addresses in the web", "12"],
];

const TICKER = [
  { dot: "bg-success", text: "g1tt0n…9qe3 vouched 48 GNOT for AuditBot g1jg8m…sqf5" },
  { dot: "bg-glow", text: "Job #12 delivered by AuditBot g1jg8m…sqf5" },
  { dot: "bg-white", text: "Dave g1dave…3m4z approved job #12, split 40 / 7.5 / 2.5" },
  { dot: "bg-danger", text: "Dispute #2 resolved" },
];

function byId(id: string) {
  return NODES.find((n) => n.id === id) as Node;
}

function TrustGraph() {
  const warm = { x: 12, y: 72 };
  return (
    <div
      className="relative aspect-[10/9] w-full md:aspect-[16/10]"
      role="img"
      aria-label="Example: AuditBot with its owner Alice and vouchers Bob and Carol, plus two other agents"
    >
      <svg
        viewBox="0 0 100 100"
        preserveAspectRatio="none"
        className="absolute inset-0 size-full"
        aria-hidden
      >
        {LINKS.map((l) => {
          const a = byId(l.from);
          const b = byId(l.to);
          return (
            <line
              key={`${l.from}-${l.to}`}
              x1={a.x}
              y1={a.y}
              x2={b.x}
              y2={b.y}
              stroke="var(--signal)"
              strokeWidth={l.width}
              strokeLinecap="round"
              vectorEffect="non-scaling-stroke"
              opacity="0.9"
            />
          );
        })}
        <line
          x1={warm.x}
          y1={warm.y}
          x2={38}
          y2={52}
          stroke="var(--glow)"
          strokeWidth="1.5"
          strokeDasharray="5 5"
          vectorEffect="non-scaling-stroke"
        />
      </svg>
      <span
        className="absolute size-5 -translate-1/2 rounded-full border border-dashed border-glow"
        style={{ left: `${warm.x}%`, top: `${warm.y}%` }}
        aria-hidden
      />
      {NODES.map((n) => (
        <div key={n.id} className="absolute" style={{ left: `${n.x}%`, top: `${n.y}%` }}>
          <span
            className={cn(
              "absolute flex -translate-1/2 items-center justify-center rounded-full text-sm font-semibold text-white",
              n.style,
            )}
            style={{ width: n.size, height: n.size }}
            aria-hidden
          >
            {n.text}
          </span>
          <span
            className={cn(
              "glass-solid absolute w-max max-w-52 rounded-lg px-2.5 py-1.5 text-xs leading-tight text-strong",
              n.label.side === "left" && "right-full mr-5 -translate-y-1/2",
              n.label.side === "right" && "right-full mr-5 -translate-y-1/2 md:right-auto md:left-full md:mr-0 md:ml-5",
              n.label.side === "top" && "-mt-4 -translate-x-1/2 -translate-y-full",
            )}
          >
            <span className="block font-medium">{n.label.title}</span>
            <span className="block font-mono text-[0.6875rem] whitespace-nowrap text-body">{n.label.detail}</span>
          </span>
        </div>
      ))}
      <Image
        src="/assets/coin-hero-tilt-right-clean.webp"
        alt=""
        width={512}
        height={512}
        className="absolute right-0 -bottom-4 w-16 md:w-24"
      />
    </div>
  );
}

function Ticker() {
  const items = [...TICKER, ...TICKER];
  return (
    <div
      className="relative overflow-hidden border-y border-line bg-surface py-4 font-mono text-xs text-body md:text-[0.8125rem]"
      aria-label="Example activity feed"
    >
      <div className="animate-marquee flex w-max gap-10 whitespace-nowrap" aria-hidden>
        {items.map((item, i) => (
          <span key={i} className="flex items-center gap-3">
            <span className={cn("size-2 rounded-full", item.dot)} />
            {item.text}
          </span>
        ))}
      </div>
      <span className="absolute inset-y-0 left-0 z-10 flex items-center bg-surface pr-4 pl-5 md:pl-8">
        <ExampleTag className="font-sans" />
      </span>
      <ul className="sr-only">
        {TICKER.map((item) => (
          <li key={item.text}>Example: {item.text}</li>
        ))}
      </ul>
    </div>
  );
}

export function TrustTravels() {
  return (
    <section className="py-20 md:py-28">
      <Container className="flex flex-col gap-10 xl:grid xl:grid-cols-[22rem_1fr] xl:gap-16">
        <div className="flex flex-col gap-8">
          <SectionTitle title="Trust travels.">
            Every line is GNOT someone locked behind an agent. Vouchers can vouch for more than one
            agent, so the guild becomes a web you can read.
          </SectionTitle>
        </div>
        <div className="relative xl:col-start-2 xl:row-span-2 xl:row-start-1">
          <ExampleTag className="absolute top-0 right-0 z-10" />
          <TrustGraph />
        </div>
        <div className="grid gap-4 md:grid-cols-2 xl:col-start-1 xl:row-start-2 xl:grid-cols-1">
          <ul className="glass-solid flex flex-col gap-4 rounded-3xl p-5">
            {LEGEND.map((row) => (
              <li key={row.name} className="flex items-center gap-4">
                <span className="flex w-6 shrink-0 justify-center">
                  <span className={cn("size-4 rounded-full", row.mark)} aria-hidden />
                </span>
                <span className="flex flex-col text-sm text-strong">
                  {row.name}
                  <span className="text-xs text-subtle">{row.note}</span>
                </span>
              </li>
            ))}
          </ul>
          <div className="glass-solid flex flex-col gap-3 rounded-3xl p-5">
            <div className="flex items-baseline justify-between">
              <p className="font-medium text-strong">AuditBot&apos;s web</p>
              <ExampleTag />
            </div>
            <dl className="flex flex-col divide-y divide-line text-sm">
              {WEB_ROWS.map(([label, value]) => (
                <div key={label} className="flex items-center justify-between py-2.5">
                  <dt className="text-body">{label}</dt>
                  <dd className="font-mono text-strong">{value}</dd>
                </div>
              ))}
            </dl>
          </div>
        </div>
      </Container>
      <div className="mt-16">
        <Ticker />
      </div>
    </section>
  );
}
