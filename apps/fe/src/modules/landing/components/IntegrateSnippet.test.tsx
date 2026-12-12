import { render, screen } from "@testing-library/react";
import { describe, expect, it } from "vitest";
import { IntegrateSnippet } from "./IntegrateSnippet";

describe("IntegrateSnippet", () => {
  it("imports the deployed realm path and uses The Snug's threshold", () => {
    const { container } = render(<IntegrateSnippet />);
    const code = container.querySelector("pre code")?.textContent ?? "";
    expect(code).toContain('import "gno.land/r/g1test/hireling/v1"');
    expect(code).toContain("hireling.IsTrusted(caller, 50)");
    expect(screen.getByRole("button", { name: "Copy code" })).toBeInTheDocument();
  });
});
