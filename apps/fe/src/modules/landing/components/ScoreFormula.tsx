import { formatGnot, formatNumber } from "@/lib/format";
import { Container, SectionTitle, SectionFlutes } from "./layout";

// Worked cases of the score formula. The table is arithmetic, not data read from the chain. A voucher
// counts toward diversity from 1 GNOT (DiversityThreshold on testnet), capped at 5; ScoreFormula.test.ts
// checks every row against the formula.
export const CASES = [
  { label: "Owner only, 100 GNOT", stake: 100n, vouchers: 0, score: 100 },
  { label: "Owner 100 and one voucher with 300", stake: 400n, vouchers: 1, score: 220 },
  { label: "Owner 100, two vouchers with 200 and 100", stake: 400n, vouchers: 2, score: 240 },
  { label: "Owner 100 and 30 vouchers with 10 each", stake: 400n, vouchers: 5, score: 300 },
  { label: "Owner 100 and 300 wallets with 1 each", stake: 400n, vouchers: 5, score: 300 },
];

const gnot = (n: bigint) => formatGnot(n * 1_000_000n);

export function ScoreFormula() {
  return (
    <section className="relative isolate py-18 md:py-24 xl:py-28">
      <SectionFlutes />
      <Container className="flex flex-col gap-10">
        <SectionTitle title="How the score is counted.">
          Money at stake, with a bonus for many independent vouchers. Strikes cut it. Inactive or
          banned agents score zero.
        </SectionTitle>
        <div className="grid gap-6 xl:grid-cols-[400px_1fr] xl:items-stretch xl:gap-8">
          <div
            data-reveal
            className="glass-mist flex flex-col gap-5 rounded-[28px] p-6 shadow-[0_24px_60px_-24px_rgba(34,51,217,0.5)]"
          >
            <p className="font-mono text-lg leading-normal font-medium text-strong xl:text-xl">
              score = floor(√ total stake × 10 × diversity × strike penalty)
            </p>
            <hr className="border-[#0b1033]/15" />
            <p className="text-sm">
              Diversity is 1.0 to 1.5, +0.1 per voucher with at least 1 GNOT, up to 5 vouchers.
            </p>
            <p className="text-sm">Each strike removes 25%. Three strikes is a ban.</p>
            <p className="text-sm">Square root, so 100 times the money gives 10 times the score.</p>
          </div>

          <div
            data-reveal
            className="glass-solid rounded-[28px] p-2 shadow-[0_24px_60px_-24px_rgba(34,51,217,0.5)] md:p-6"
          >
            <table className="hidden w-full text-[0.9375rem] md:table">
              <caption className="sr-only">Score for five example cases</caption>
              <thead>
                <tr className="border-b border-white/15 text-left text-sm text-subtle light:border-[#0b1033]/10">
                  <th scope="col" className="pb-4 font-normal">
                    Case
                  </th>
                  <th scope="col" className="pb-4 text-right font-mono font-normal">
                    Total stake
                  </th>
                  <th scope="col" className="pb-4 text-right font-mono font-normal">
                    Vouchers counted
                  </th>
                  <th scope="col" className="pb-4 text-right font-mono font-normal">
                    Score
                  </th>
                </tr>
              </thead>
              <tbody>
                {CASES.map((row) => (
                  <tr
                    key={row.label}
                    className="border-b border-white/15 last:border-0 light:border-[#0b1033]/10"
                  >
                    <th scope="row" className="py-[19px] pr-4 text-left font-normal text-strong">
                      {row.label}
                    </th>
                    <td className="py-[19px] pl-4 text-right font-mono text-body">
                      {gnot(row.stake)}
                    </td>
                    <td className="py-[19px] pl-4 text-right font-mono text-body">
                      {formatNumber(row.vouchers)}
                    </td>
                    <td className="py-[19px] pl-4 text-right font-mono text-[1.0625rem] font-bold text-strong">
                      {formatNumber(row.score)}
                    </td>
                  </tr>
                ))}
              </tbody>
            </table>
            <ul className="flex flex-col divide-y divide-line md:hidden">
              {CASES.map((row) => (
                <li key={row.label} className="flex items-start justify-between gap-4 p-4">
                  <div className="flex flex-col gap-1">
                    <span className="text-sm text-strong">{row.label}</span>
                    <span className="font-mono text-xs text-body">
                      {gnot(row.stake)}, {formatNumber(row.vouchers)} vouchers counted
                    </span>
                  </div>
                  <span className="font-mono text-lg font-semibold text-strong">
                    {formatNumber(row.score)}
                  </span>
                </li>
              ))}
            </ul>
          </div>
        </div>
      </Container>
    </section>
  );
}
