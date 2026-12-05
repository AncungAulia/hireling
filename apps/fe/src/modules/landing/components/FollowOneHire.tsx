import { CircleAlert, Lock, Percent, Scissors, Undo2 } from "lucide-react";
import Image from "next/image";
import { cn } from "@/lib/utils";
import { Container, SectionTitle, SectionFlutes } from "./layout";

// A worked example with named people. Every number is what the contract does for a 50 GNOT job.
// Layout: the Follow One Hire frames place every part on a stage as wide as the frame
// (390 / 834 / 1440). [phone, tablet, desktop] boxes are [x, y, w, h] in frame pixels.
type Box = [number, number, number, number];
type Boxes = [Box, Box, Box];

function place([m, t, d]: Boxes): React.CSSProperties {
  const v: Record<string, string> = {};
  (["m", "t", "d"] as const).forEach((k, i) => {
    const [x, y, w, h] = [m, t, d][i];
    v[`--x${k}`] = `${x}px`;
    v[`--y${k}`] = `${y}px`;
    v[`--w${k}`] = `${w}px`;
    v[`--h${k}`] = `${h}px`;
  });
  return v as React.CSSProperties;
}

const PLACED =
  "absolute left-(--xm) top-(--ym) w-(--wm) h-(--hm) md:left-(--xt) md:top-(--yt) md:w-(--wt) md:h-(--ht) xl:left-(--xd) xl:top-(--yd) xl:w-(--wd) xl:h-(--hd)";

const CHEAT_STATS = [
  { icon: Undo2, value: "55", label: "back to the client" },
  { icon: Scissors, value: "-100", label: "from the owner's self-stake" },
  { icon: Percent, value: "-10% max", label: "per voucher, 2× price cap in total" },
  { icon: CircleAlert, value: "1", label: "strike, 3 means banned" },
];

const COIN = "/assets/coin-front-clean.webp";

function Coin({ className, style }: { className?: string; style?: React.CSSProperties }) {
  return (
    <Image
      src={COIN}
      alt=""
      width={512}
      height={512}
      className={cn("absolute", className)}
      style={style}
    />
  );
}

const STATIONS: {
  title: string;
  value?: string;
  unit?: string;
  text: string;
  box: Boxes;
  art: React.ReactNode;
  settle?: boolean;
}[] = [
  {
    title: "Stake",
    value: "100",
    unit: "GNOT self-stake",
    text: "The owner locks 100 GNOT behind the agent.",
    box: [
      [80, 339, 294, 343],
      [40, 804, 332, 395],
      [120, 485, 260, 432],
    ],
    art: (
      <div className="relative h-[122px] md:h-[180px] xl:h-[194px]">
        <Coin className="top-[28px] left-0 w-[87px] -rotate-5 md:top-10 md:w-32 xl:top-[43px] xl:w-[139px]" />
        <Coin className="top-4 left-5 w-20 md:top-6 md:left-[30px] md:w-[118px] xl:top-[25px] xl:left-8 xl:w-32" />
        <Coin className="top-0 left-[33px] w-[87px] rotate-5 md:left-[49px] md:w-32 xl:left-[52px] xl:w-[139px]" />
      </div>
    ),
  },
  {
    title: "Vouch",
    value: "400",
    unit: "GNOT at stake",
    text: "Voucher A adds 200, Voucher B adds 100. The agent's score rises to 240.",
    box: [
      [80, 702, 294, 322],
      [462, 758, 332, 385],
      [400, 445, 260, 398],
    ],
    art: (
      <div className="relative h-[101px] md:h-[147px] xl:h-[137px]">
        <Coin className="top-[3px] left-[47px] w-24 md:left-[25px] md:w-35 xl:top-1 xl:left-0 xl:w-[130px]" />
        <Coin className="top-[3px] left-[107px] w-24 md:left-28 md:w-35 xl:top-1 xl:left-[74px] xl:w-[130px]" />
      </div>
    ),
  },
  {
    title: "Hire",
    value: "50",
    unit: "GNOT in escrow",
    text: "The client pays 50 GNOT into escrow. The agent delivers in 2 days.",
    box: [
      [80, 1044, 294, 337],
      [40, 340, 332, 388],
      [680, 307, 280, 401],
    ],
    art: (
      <div className="relative h-[116px] rounded-[20px] border border-(--seal-line) bg-black/20 md:h-[150px] xl:h-[140px] light:bg-white/60">
        <Coin className="top-3.5 left-1/2 w-22 -translate-x-1/2 md:top-4 md:w-[118px] xl:top-[15px] xl:w-[110px]" />
        <span className="absolute top-3 right-3 flex size-[34px] items-center justify-center rounded-full border border-(--seal-line) bg-white/10">
          <Lock className="size-4 text-strong" aria-hidden />
        </span>
      </div>
    ),
  },
  {
    title: "Settle",
    text: "The client approves. The 50 splits on chain, in the same block.",
    settle: true,
    box: [
      [80, 1401, 294, 317],
      [462, 300, 332, 357],
      [980, 239, 340, 371],
    ],
    art: (
      <>
        <div className="flex h-[162px] items-end justify-between px-0.5 md:h-[182px] xl:h-[184px]">
          {[
            { w: "w-[90px] md:w-28 xl:w-[118px]", value: "40", label: "Owner" },
            { w: "w-11", value: "7.5", label: "Vouchers" },
            { w: "w-8", value: "2.5", label: "Treasury" },
          ].map((part) => (
            <div key={part.label} className="flex flex-col items-center gap-1.5">
              <Image src={COIN} alt="" width={512} height={512} className={part.w} />
              <span className="font-mono text-xl font-bold">{part.value}</span>
              <span className="text-xs text-white/80">{part.label}</span>
            </div>
          ))}
        </div>
        <div className="flex h-2.5 w-full overflow-hidden rounded-full" aria-hidden>
          <span className="w-[77.5%] bg-white" />
          <span className="w-[16.7%] bg-[#9aa8ff]" />
          <span className="w-[5.8%] bg-[#5cf2a6]" />
        </div>
      </>
    ),
  },
];

const MARKERS: Boxes[] = [
  [
    [16, 357, 40, 40],
    [379, 864, 40, 40],
    [310, 980, 40, 40],
  ],
  [
    [22, 720, 40, 40],
    [415, 818, 40, 40],
    [590, 877, 40, 40],
  ],
  [
    [10, 1062, 40, 40],
    [379, 672, 40, 40],
    [880, 743, 40, 40],
  ],
  [
    [16, 1419, 40, 40],
    [415, 350, 40, 40],
    [1230, 631, 40, 40],
  ],
];

// Money and dispute paths, copied from each frame.
const PATHS = [
  {
    show: "md:hidden",
    draw: "down" as const,
    w: 390,
    h: 2600,
    money: "M36 271c0 53 0 53 0 106 0 182 6 182 6 363 0 171-12 171-12 342 0 179 6 179 6 357",
    dispute: "M30 1102c0 30 38 20 38 64l0 616",
  },
  {
    show: "hidden md:block xl:hidden",
    draw: "up" as const,
    w: 834,
    h: 2000,
    money: "M417 1295c0-205-18-205-18-411 0-23 36-23 36-46 0-73-36-73-36-146 0-161 36-161 36-322",
    dispute: "M399 712c0 54-29 54-69 54l-270 0c-40 0-40 0-40 40l0 548c0 40 40 30 40 60",
  },
  {
    show: "hidden xl:block",
    draw: "right" as const,
    w: 1440,
    h: 1360,
    // Ends at marker 4 (the frame runs it 70 px further).
    money: "M175 1020C502 1020 825 732 1250 651",
    dispute: "M900 785c0 148 110 175 110 325",
  },
];

export function FollowOneHire() {
  return (
    <section className="relative isolate h-[2197px] overflow-hidden md:h-[1724px] xl:h-[1340px]">
      <SectionFlutes />
      <div className="absolute inset-y-0 left-1/2 w-[390px] -translate-x-1/2 md:w-[834px] xl:w-[1440px]">
        <div className="pointer-events-none" aria-hidden>
          <div
            className={cn(PLACED, "rounded-[50%] bg-(image:--col-glow-1) blur-[80px]")}
            style={place([
              [-120, 300, 320, 1100],
              [160, 500, 520, 900],
              [120, 560, 760, 560],
            ])}
          />
          <div
            className={cn(PLACED, "rounded-[50%] bg-(image:--col-glow-2) blur-[70px]")}
            style={place([
              [120, 200, 320, 320],
              [420, 160, 420, 420],
              [900, 160, 560, 560],
            ])}
          />
          {PATHS.map((p) => (
            <svg
              key={p.w}
              data-draw={p.draw}
              viewBox={`0 0 ${p.w} ${p.h}`}
              width={p.w}
              height={p.h}
              className={cn("absolute top-0 left-0 overflow-visible", p.show)}
            >
              <defs>
                <linearGradient id={`money-${p.w}`} x1="0" y1="1" x2="1" y2="0">
                  <stop offset="0" stopColor="#4a5bff" />
                  <stop offset="1" stopColor="#3fe0ff" />
                </linearGradient>
                <filter id={`blur-${p.w}`}>
                  <feGaussianBlur stdDeviation="5" />
                </filter>
              </defs>
              <path
                d={p.money}
                fill="none"
                stroke="#3fe0ff59"
                strokeWidth="12"
                filter={`url(#blur-${p.w})`}
              />
              <path
                d={p.money}
                fill="none"
                stroke={`url(#money-${p.w})`}
                strokeWidth="3"
                strokeLinecap="round"
              />
              <path
                d={p.dispute}
                fill="none"
                stroke="#ff7a7a"
                strokeWidth="2"
                strokeDasharray="4 6"
              />
            </svg>
          ))}
        </div>

        <Container className="relative pt-18 md:pt-24 xl:max-w-none xl:px-30 xl:pt-28">
          <SectionTitle
            title="Follow 50 GNOT through one hire."
            className="max-w-[420px] [&_p]:max-w-[380px]"
            titleClassName="tracking-[-2px] leading-[1.04]"
          >
            Every number below is what the contract does. No estimates.
          </SectionTitle>
        </Container>

        <div
          data-reveal
          className={cn(PLACED, "flex items-center gap-1.5")}
          style={place([
            [0, 235, 171, 72],
            [362, 1240, 207, 110],
            [120, 965, 203, 110],
          ])}
        >
          <Image src={COIN} alt="" width={512} height={512} className="h-full w-auto" />
          <span className="self-end rounded-full border border-(--seal-line) bg-(image:--seal-bg) px-3.5 py-2 font-mono text-sm font-bold whitespace-nowrap text-strong md:self-center xl:self-end">
            50 GNOT
          </span>
        </div>

        {MARKERS.map((box, i) => (
          <span
            key={i}
            data-reveal
            className={cn(
              PLACED,
              "flex items-center justify-center rounded-full border border-(--seal-line) bg-(image:--seal-bg) font-mono text-[0.9375rem] font-bold text-strong backdrop-blur-xl",
              i === 3 && "border-transparent bg-[#4a5bff] bg-none text-white",
            )}
            style={place(box)}
          >
            {i + 1}
          </span>
        ))}

        {STATIONS.map((s) => (
          <article
            key={s.title}
            data-reveal
            className={cn(
              PLACED,
              "lift flex flex-col gap-3 rounded-3xl border p-[22px] backdrop-blur-xl md:p-7",
              s.settle
                ? "border-white/30 bg-linear-to-br from-[#5566ff] to-[#2233d9] text-white md:p-8"
                : "border-(--seal-line) bg-(image:--seal-bg) text-strong",
            )}
            style={place(s.box)}
          >
            <h3 className="text-[0.9375rem] font-bold">{s.title}</h3>
            {s.art}
            {s.value && (
              <div className="flex flex-col gap-1">
                <p className="font-mono text-4xl leading-none font-bold tracking-[-1px] xl:text-[2.5rem]">
                  {s.value}
                </p>
                <p className="text-[0.8125rem] text-subtle">{s.unit}</p>
              </div>
            )}
            <p
              className={cn(
                "text-[0.9375rem] leading-normal",
                s.settle ? "text-white/90" : "text-body",
              )}
            >
              {s.text}
            </p>
          </article>
        ))}

        <div
          data-reveal
          className={cn(
            PLACED,
            "flex flex-col gap-6 rounded-3xl border border-danger/40 bg-danger-soft p-6 md:p-8 xl:flex-row xl:items-center xl:gap-10",
          )}
          style={place([
            [16, 1782, 358, 369],
            [40, 1414, 754, 256],
            [120, 1110, 1200, 176],
          ])}
        >
          <div className="xl:w-[340px] xl:shrink-0">
            <p className="text-sm font-semibold text-danger">If the agent cheats</p>
            <p className="mt-2 text-xl leading-[1.3] text-strong md:text-[1.375rem]">
              The client opens a dispute, three jurors vote guilty.
            </p>
          </div>
          <ul className="grid flex-1 grid-cols-2 gap-x-4 gap-y-6 md:grid-cols-4 md:gap-5 xl:gap-10">
            {CHEAT_STATS.map(({ icon: Icon, value, label }) => (
              <li key={label} className="flex flex-col gap-2">
                <Icon className="size-5 text-danger" aria-hidden />
                <span className="font-mono text-[1.625rem] leading-none font-bold text-danger md:text-3xl">
                  {value}
                </span>
                <span className="text-sm text-body">{label}</span>
              </li>
            ))}
          </ul>
        </div>
      </div>
    </section>
  );
}
