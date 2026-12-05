import { describe, expect, it } from "vitest";
import { linkProps } from "./utils";

describe("linkProps", () => {
  it("opens links that leave the page in a new tab", () => {
    expect(linkProps("https://gno.land/r/x")).toEqual({
      target: "_blank",
      rel: "noopener noreferrer",
    });
  });

  it("keeps in-page section links in the same tab", () => {
    expect(linkProps("#lookup")).toEqual({});
  });

  it("keeps links to the site's own paths in the same tab", () => {
    expect(linkProps("/")).toEqual({});
    expect(linkProps("/#lookup")).toEqual({});
  });

  it("treats a protocol-relative link as leaving the site", () => {
    expect(linkProps("//example.com")).toEqual({ target: "_blank", rel: "noopener noreferrer" });
  });
});
