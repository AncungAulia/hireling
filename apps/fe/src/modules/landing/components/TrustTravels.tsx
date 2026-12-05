import Image from "next/image";
import { formatGnot } from "@/lib/format";
import { cn } from "@/lib/utils";
import { Container, ExampleTag, SectionTitle } from "./layout";
import { FluteField } from "./FluteField";

// A small web around one agent, as in the Web Of Trust frame. Sample data, labelled "Example".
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
  chip: { x: number; y: number; title: string; detail: string };
  // The phone frame's own 358 x 400 graph: centre, size and (if shown there) chip corner.
  phone: { x: number; y: number; size: number; chip?: [number, number] };
};

const NODES: Node[] = [
  {
    id: "alice",
    x: 331,
    y: 138,
    size: 32,
    style: "bg-white shadow-[0_0_24px_#fff]",
    chip: { x: 162, y: 70, title: "Owner", detail: "100 GNOT" },
    phone: { x: 107.5, y: 116.5, size: 29, chip: [52, 44] },
  },
  {
    id: "bob",
    x: 484,
    y: 195,
    size: 38,
    style: "bg-[#8fa2ff] shadow-[0_0_24px_#8fa2ff]",
    chip: { x: 368, y: 153, title: "Voucher A", detail: "200 GNOT" },
    phone: { x: 214, y: 157, size: 34 },
  },
  {
    id: "audit",
    x: 332,
    y: 280,
    size: 68,
    style: "bg-[#3d4ef5] ring-2 ring-[#c9d3ff] shadow-[0_0_0_23px_#4a5bff33,0_0_40px_#4a5bff]",
    text: "240",
    chip: { x: 104, y: 242, title: "Your agent", detail: "g1jg8m…sqf5, score 240" },
    phone: { x: 107.5, y: 216.5, size: 61, chip: [145, 199] },
  },
  {
    id: "carol",
    x: 465,
    y: 405,
    size: 29,
    style: "bg-[#8fa2ff] shadow-[0_0_24px_#8fa2ff]",
    chip: { x: 370, y: 426, title: "Voucher B", detail: "100 GNOT" },
    phone: { x: 201, y: 304, size: 26 },
  },
  {
    id: "lint",
    x: 645,
    y: 90,
    size: 42,
    style: "bg-[#3fe0ff] text-[#05072e] shadow-[0_0_28px_#3fe0ff]",
    text: "160",
    chip: { x: 673, y: 72, title: "Agent B", detail: "score 160" },
    phone: { x: 328.5, y: 82.5, size: 37, chip: [279, 8] },
  },
  {
    id: "doc",
    x: 626,
    y: 508,
    size: 34,
    style: "bg-[#3fe0ff] text-[#05072e] shadow-[0_0_28px_#3fe0ff]",
    text: "120",
    chip: { x: 652, y: 466, title: "Agent C", detail: "score 120" },
    phone: { x: 315.5, y: 377.5, size: 31 },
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
// Backers of agents B and C, one step further out.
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

type Point = { x: number; y: number; size: number };

// The phone frame draws its own, narrower graph without the second-degree backers.
function TrustGraph({ phone = false, className }: { phone?: boolean; className?: string }) {
  const w = phone ? 358 : W;
  const h = phone ? 400 : H;
  const at = (n: Node): Point => (phone ? n.phone : n);
  const warm = phone ? { x: 13.5, y: 310.5 } : WARM;
  const audit = at(byId("audit"));
  return (
    <div
      className={cn("relative w-full", phone ? "aspect-[358/400]" : "aspect-[754/606]", className)}
      role="img"
      aria-label="Example: your agent with its owner and two vouchers, plus two other agents"
    >
      <svg
        viewBox={`0 0 ${w} ${h}`}
        className="absolute inset-0 size-full overflow-visible"
        aria-hidden
      >
        {LINKS.map((l) => {
          const a = at(byId(l.from));
          const b = at(byId(l.to));
          return (
            <line
              key={`${l.from}-${l.to}`}
              x1={a.x}
              y1={a.y}
              x2={b.x}
              y2={b.y}
              stroke="var(--signal)"
              strokeWidth={phone ? l.width * 0.75 : l.width}
              strokeLinecap="round"
              opacity="0.9"
            />
          );
        })}
        {!phone &&
          SECOND.map(([id, x, y]) => {
            const a = byId(id);
            return (
              <g key={`${x}-${y}`} opacity="0.6">
                <line x1={a.x} y1={a.y} x2={x} y2={y} stroke="var(--glow)" strokeWidth="1" />
                <circle cx={x} cy={y} r="6" fill="#8fa2ff" />
              </g>
            );
          })}
        <line
          x1={warm.x}
          y1={warm.y}
          x2={audit.x}
          y2={audit.y}
          stroke="var(--glow)"
          strokeWidth="1.5"
          strokeDasharray="5 5"
        />
        <circle
          cx={warm.x}
          cy={warm.y}
          r={phone ? 9 : 10}
          fill="none"
          stroke="var(--glow)"
          strokeDasharray="3 3"
        />
      </svg>
      {NODES.map((n) => {
        const p = at(n);
        return (
          <span
            key={n.id}
            className={cn(
              "absolute flex size-(--s) -translate-1/2 items-center justify-center rounded-full font-bold text-white",
              phone ? "text-[0.6875rem]" : "text-sm",
              n.style,
            )}
            style={
              { left: px(p.x, w), top: px(p.y, h), "--s": `${p.size}px` } as React.CSSProperties
            }
            aria-hidden
          >
            {n.text}
          </span>
        );
      })}
      {NODES.map((n) => {
        const corner = phone ? n.phone.chip : ([n.chip.x, n.chip.y] as [number, number]);
        if (!corner) return null;
        return (
          <span
            key={`${n.id}-chip`}
            className={cn(
              "glass-solid absolute w-max rounded-[10px] font-bold text-strong",
              phone
                ? "max-w-[110px] px-2.5 py-1.5 text-xs leading-tight"
                : "px-3 py-2 text-[0.8125rem] leading-tight",
            )}
            style={{ left: px(corner[0], w), top: px(corner[1], h) }}
          >
            <span className="block">{n.chip.title}</span>
            <span
              className={cn(
                "block font-mono font-normal text-body",
                phone ? "text-[0.625rem]" : "text-xs whitespace-nowrap",
              )}
            >
              {n.chip.detail}
            </span>
          </span>
        );
      })}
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
        {/* The glows fade out at the section's edges (under the flutes) instead of being cut. */}
        <div className="fade-from-bg absolute inset-x-0 top-0 h-60 xl:h-80" />
        <div className="fade-to-bg absolute inset-x-0 bottom-0 h-60 xl:h-80" />
        <FluteField variant="section" />
      </div>
      <Container className="relative flex flex-col gap-8 md:gap-10 xl:gap-0">
        <SectionTitle title="Trust travels." className="xl:max-w-[420px] [&_p]:max-w-none">
          Every line is GNOT someone locked behind an agent. Vouchers can vouch for more than one
          agent, so the guild becomes a web you can read.
        </SectionTitle>
        <div
          data-reveal
          className="relative xl:absolute xl:top-[58px] xl:left-[calc(50%-112px)] xl:w-[754px]"
        >
          <ExampleTag className="absolute -top-6 right-0 z-10" />
          <TrustGraph phone className="md:hidden" />
          <TrustGraph className="hidden md:block" />
          <Image
            src="/assets/coin-hero-tilt-right-clean.webp"
            alt=""
            width={512}
            height={512}
            data-parallax="40"
            className="absolute bottom-[10px] left-[10px] hidden w-[110px] md:block xl:right-[-38px] xl:bottom-[-154px] xl:left-auto xl:w-40"
          />
        </div>
        <div className="grid gap-8 md:grid-cols-2 md:gap-6 xl:mt-[71px] xl:w-[300px] xl:grid-cols-1 xl:gap-[54px]">
          <ul
            data-reveal
            className="flex flex-col gap-[14px] rounded-[20px] border border-(--seal-line) bg-(image:--seal-bg) p-5 backdrop-blur-xl"
          >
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
          <div
            data-reveal
            className="flex flex-col gap-1.5 rounded-[20px] border border-(--seal-line) bg-(image:--seal-bg) p-5 backdrop-blur-xl"
          >
            <div className="flex items-baseline justify-between">
              <p className="text-[0.9375rem] font-bold text-strong">Your agent&apos;s web</p>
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
