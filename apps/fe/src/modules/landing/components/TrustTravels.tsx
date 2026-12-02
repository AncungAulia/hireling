import Image from "next/image";
import { formatGnot } from "@/lib/format";
import { cn } from "@/lib/utils";
import { Container, ExampleTag, SectionTitle } from "./layout";

// A small web around AuditBot, as in the Web Of Trust frame. Sample data, labelled "Example".
// x and y are the node centres in the 754 x 606 graph of the tablet frame (desktop uses the same
// graph at the same size); the chip is placed by its top-left corner in the same space.
const W = 754;
const H = 606;
const px = (v: number, of: number) => `${(v / of) * 100}%`;

type Node = {
  id: string;
  x: number;
  y: number;
  size: number;
  style: string;
  text?: string;
  chip: { x: number; y: number; title: string; detail: string; phone?: boolean };
};

const NODES: Node[] = [
  {
    id: "alice",
    x: 331,
    y: 138,
    size: 32,
    style: "bg-white shadow-[0_0_24px_#fff]",
    chip: { x: 162, y: 70, title: "Alice, owner", detail: "100 GNOT", phone: true },
  },
  {
    id: "bob",
    x: 484,
    y: 195,
    size: 38,
    style: "bg-[#8fa2ff] shadow-[0_0_24px_#8fa2ff]",
    chip: { x: 368, y: 153, title: "Bob", detail: "200 GNOT" },
  },
  {
    id: "audit",
    x: 332,
    y: 280,
    size: 68,
    style: "bg-[#3d4ef5] ring-2 ring-[#c9d3ff] shadow-[0_0_0_23px_#4a5bff33,0_0_40px_#4a5bff]",
    text: "240",
    chip: { x: 104, y: 242, title: "AuditBot", detail: "g1jg8m…sqf5, score 240", phone: true },
  },
  {
    id: "carol",
    x: 465,
    y: 405,
    size: 29,
    style: "bg-[#8fa2ff] shadow-[0_0_24px_#8fa2ff]",
    chip: { x: 370, y: 426, title: "Carol", detail: "100 GNOT" },
  },
  {
    id: "lint",
    x: 645,
    y: 90,
    size: 42,
    style: "bg-[#3fe0ff] text-[#05072e] shadow-[0_0_28px_#3fe0ff]",
    text: "160",
    chip: { x: 673, y: 72, title: "LintBot", detail: "score 160", phone: true },
  },
  {
    id: "doc",
    x: 626,
    y: 508,
    size: 34,
    style: "bg-[#3fe0ff] text-[#05072e] shadow-[0_0_28px_#3fe0ff]",
    text: "120",
    chip: { x: 652, y: 466, title: "DocBot", detail: "score 120" },
  },
];

// Lines between node ids. Width follows the GNOT locked.
const LINKS: { from: string; to: string; width: number }[] = [
  { from: "alice", to: "audit", width: 2 },
  { from: "bob", to: "audit", width: 4 },
  { from: "carol", to: "audit", width: 2 },
  { from: "bob", to: "lint", width: 3 },
  { from: "bob", to: "doc", width: 3 },
  { from: "carol", to: "doc", width: 2 },
];
const WARM = { x: 199, y: 414 };
// Backers of LintBot and DocBot, one step further out.
const SECOND: [string, number, number][] = [
  ["lint", 712, 24],
  ["lint", 702, 157],
  ["lint", 579, 14],
  ["doc", 702, 575],
  ["doc", 560, 594],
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

function byId(id: string) {
  return NODES.find((n) => n.id === id) as Node;
}

function TrustGraph({ className }: { className?: string }) {
  return (
    <div
      className={cn("relative aspect-[754/606] w-full", className)}
      role="img"
      aria-label="Example: AuditBot with its owner Alice and vouchers Bob and Carol, plus two other agents"
    >
      <svg
        viewBox={`0 0 ${W} ${H}`}
        className="absolute inset-0 size-full overflow-visible"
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
              opacity="0.9"
            />
          );
        })}
        {SECOND.map(([id, x, y]) => {
          const a = byId(id);
          return (
            <g key={`${x}-${y}`} opacity="0.6">
              <line x1={a.x} y1={a.y} x2={x} y2={y} stroke="var(--glow)" strokeWidth="1" />
              <circle cx={x} cy={y} r="6" fill="#8fa2ff" />
            </g>
          );
        })}
        <line
          x1={WARM.x}
          y1={WARM.y}
          x2={byId("audit").x}
          y2={byId("audit").y}
          stroke="var(--glow)"
          strokeWidth="1.5"
          strokeDasharray="5 5"
        />
        <circle
          cx={WARM.x}
          cy={WARM.y}
          r="10"
          fill="none"
          stroke="var(--glow)"
          strokeDasharray="3 3"
        />
      </svg>
      {NODES.map((n) => (
        <span
          key={n.id}
          className={cn(
            "absolute flex size-(--s) -translate-1/2 items-center justify-center rounded-full text-sm font-bold text-white max-md:scale-[0.6]",
            n.style,
          )}
          style={{ left: px(n.x, W), top: px(n.y, H), "--s": `${n.size}px` } as React.CSSProperties}
          aria-hidden
        >
          {n.text}
        </span>
      ))}
      {NODES.map((n) => (
        <span
          key={`${n.id}-chip`}
          className={cn(
            "glass-solid absolute w-max rounded-[10px] px-3 py-2 text-[0.8125rem] leading-tight font-bold text-strong",
            !n.chip.phone && "max-md:hidden",
          )}
          style={{ left: px(n.chip.x, W), top: px(n.chip.y, H) }}
        >
          <span className="block">{n.chip.title}</span>
          <span className="block font-mono text-xs font-normal whitespace-nowrap text-body">
            {n.chip.detail}
          </span>
        </span>
      ))}
    </div>
  );
}

// The Web Of Trust frame: on desktop (960 px) the graph sits right of the copy column, on a tablet
// and a phone it follows the copy, with the two cards after it.
export function TrustTravels() {
  return (
    <section className="relative overflow-hidden py-18 md:py-24 xl:h-[960px] xl:py-28">
      <div className="pointer-events-none absolute inset-0" aria-hidden>
        <div className="absolute top-[150px] left-[calc(50%-465px)] size-[900px] rounded-[50%] bg-(image:--col-glow-1) blur-[80px] md:top-[200px] md:left-[calc(50%-450px)] xl:top-0 xl:left-[calc(50%-120px)]" />
        <div className="absolute top-[420px] left-[calc(50%-95px)] size-[500px] rounded-[50%] bg-(image:--col-glow-2) blur-[70px] md:top-[380px] md:left-[calc(50%-37px)] xl:top-0 xl:left-[calc(50%+300px)]" />
        <div className="section-flutes absolute inset-0" />
      </div>
      <Container className="relative flex flex-col gap-8 md:gap-10 xl:gap-0">
        <SectionTitle title="Trust travels." className="xl:max-w-[420px] [&_p]:max-w-none">
          Every line is GNOT someone locked behind an agent. Vouchers can vouch for more than one
          agent, so the guild becomes a web you can read.
        </SectionTitle>
        <div className="relative xl:absolute xl:top-[58px] xl:left-[calc(50%-112px)] xl:w-[754px]">
          <ExampleTag className="absolute -top-6 right-0 z-10" />
          <TrustGraph />
          <Image
            src="/assets/coin-hero-tilt-right-clean.webp"
            alt=""
            width={512}
            height={512}
            className="absolute bottom-[10px] left-[10px] hidden w-[110px] md:block xl:right-[-38px] xl:bottom-[-154px] xl:left-auto xl:w-40"
          />
        </div>
        <div className="grid gap-8 md:grid-cols-2 md:gap-6 xl:mt-[71px] xl:w-[300px] xl:grid-cols-1 xl:gap-[54px]">
          <ul className="flex flex-col gap-[14px] rounded-[20px] border border-(--seal-line) bg-(image:--seal-bg) p-5 backdrop-blur-xl">
            {LEGEND.map((row) => (
              <li key={row.name} className="flex items-center gap-3">
                <span className="flex w-6 shrink-0 justify-center">
                  <span className={cn("size-4 rounded-full", row.mark)} aria-hidden />
                </span>
                <span className="flex flex-col text-sm font-semibold text-strong">
                  {row.name}
                  <span className="text-xs font-normal text-subtle">{row.note}</span>
                </span>
              </li>
            ))}
          </ul>
          <div className="flex flex-col gap-1.5 rounded-[20px] border border-(--seal-line) bg-(image:--seal-bg) p-5 backdrop-blur-xl">
            <div className="flex items-baseline justify-between">
              <p className="text-[0.9375rem] font-bold text-strong">AuditBot&apos;s web</p>
              <ExampleTag />
            </div>
            <dl className="flex flex-col divide-y divide-(--seal-track) text-[0.8125rem]">
              {WEB_ROWS.map(([label, value]) => (
                <div key={label} className="flex h-[33px] items-center justify-between">
                  <dt className="text-body">{label}</dt>
                  <dd className="font-mono font-semibold text-strong">{value}</dd>
                </div>
              ))}
            </dl>
          </div>
        </div>
      </Container>
    </section>
  );
}
