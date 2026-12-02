import { readFileSync } from "node:fs";
import { resolve } from "node:path";
import { expect, it } from "vitest";

it("src/app/tokens.css is byte-identical to design/tokens.css", () => {
  const copy = readFileSync(resolve(process.cwd(), "src/app/tokens.css"));
  const source = readFileSync(resolve(process.cwd(), "../../design/tokens.css"));
  expect(copy.equals(source)).toBe(true);
});
