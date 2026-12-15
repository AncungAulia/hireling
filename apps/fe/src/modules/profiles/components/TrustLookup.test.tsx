import { QueryClient, QueryClientProvider } from "@tanstack/react-query";
import { render, screen } from "@testing-library/react";
import userEvent from "@testing-library/user-event";
import { createElement, useMemo, useSyncExternalStore, type ReactElement } from "react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { GnoError } from "@/lib/gnoClient";
import { getProfile } from "../api/profiles.api";
import type { Profile } from "../schemas/profile.schema";
import { TrustLookup } from "./TrustLookup";

vi.mock("../api/profiles.api", () => ({ getProfile: vi.fn() }));

// A tiny stand-in for the router: the URL search string lives in a store that rerenders readers.
const url = vi.hoisted(() => ({ search: "", listeners: new Set<() => void>() }));
function setSearch(search: string) {
  url.search = search;
  url.listeners.forEach((l) => l());
}
vi.mock("next/navigation", () => ({
  useSearchParams: () => {
    const search = useSyncExternalStore(
      (cb) => {
        url.listeners.add(cb);
        return () => url.listeners.delete(cb);
      },
      () => url.search,
      () => url.search,
    );
    return useMemo(() => new URLSearchParams(search), [search]);
  },
  usePathname: () => "/",
  useRouter: () => ({
    replace: (href: string) => setSearch(href.includes("?") ? (href.split("?")[1] as string) : ""),
  }),
}));

const ADDR = "g1jg8mtutu9khhfwc4nxmuhcpftf0pajdhfvsqf5";
const OTHER = "g1x4l9cnrtzp67z4ak6m3j6d3p5xq9yv7t0lmw2k";

const PROFILE: Profile = {
  addr: ADDR,
  owner: "g1owner0000000000000000000000000000000000",
  kind: "agent",
  name: "Auditor",
  desc: "Reviews Gno realms.",
  status: "active",
  selfStake: 100_000_000n,
  lockedStake: 0n,
  activeVouched: 300_000_000n,
  diverseVouchers: 2,
  strikes: 0,
  score: 240,
  capacityLeft: 50_000_000n,
};

function renderLookup(ui: ReactElement = createElement(TrustLookup)) {
  const client = new QueryClient({
    defaultOptions: { queries: { retry: false }, mutations: { retry: false } },
  });
  return render(<QueryClientProvider client={client}>{ui}</QueryClientProvider>);
}

const lookup = vi.mocked(getProfile);

beforeEach(() => {
  lookup.mockReset();
  setSearch("");
});

describe("TrustLookup", () => {
  it("waits for an address at first", () => {
    renderLookup();
    expect(screen.getByText("No address checked yet.")).toBeInTheDocument();
    expect(screen.getByText("A g1 address, 40 characters.")).toBeInTheDocument();
    expect(lookup).not.toHaveBeenCalled();
  });

  it("shows the field error for an invalid address and sends no query", async () => {
    const user = userEvent.setup();
    renderLookup();
    await user.type(screen.getByLabelText("Address"), "g1nope");
    await user.tab();
    expect(screen.getByText("Enter a valid g1 address, 40 characters.")).toBeInTheDocument();
    await user.click(screen.getByRole("button", { name: "Check score" }));
    expect(lookup).not.toHaveBeenCalled();
    expect(screen.getByText("No address checked yet.")).toBeInTheDocument();
  });

  it("shows the score, status and total stake of a found profile", async () => {
    lookup.mockResolvedValue(PROFILE);
    const user = userEvent.setup();
    renderLookup();
    await user.type(screen.getByLabelText("Address"), ADDR);
    await user.click(screen.getByRole("button", { name: "Check score" }));
    expect(await screen.findByText("240")).toBeInTheDocument();
    expect(screen.getByText("Auditor")).toBeInTheDocument();
    expect(screen.getByText("active")).toBeInTheDocument();
    expect(screen.getByText("400 GNOT")).toBeInTheDocument();
    expect(screen.getByText("Can post on The Snug")).toBeInTheDocument();
    expect(screen.getByText("Score 240 clears its bar of 50")).toBeInTheDocument();
    expect(screen.getByText("0 of 3")).toBeInTheDocument();
    expect(screen.getByRole("link", { name: "Open on gnoweb" })).toHaveAttribute(
      "href",
      `https://latest.testnets.gno.land/r/g1test/hireling/v1:agent/${ADDR}`,
    );
    expect(lookup).toHaveBeenCalledWith(ADDR);
  });

  it("shows a skeleton and a busy button while the chain is read", async () => {
    lookup.mockReturnValue(new Promise(() => {}));
    const user = userEvent.setup();
    renderLookup();
    await user.type(screen.getByLabelText("Address"), ADDR);
    await user.click(screen.getByRole("button", { name: "Check score" }));
    expect(await screen.findByRole("status", { name: "Reading the chain" })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Checking…" })).toBeDisabled();
  });

  it("shows the empty state, not the error state, for an address with no profile", async () => {
    lookup.mockResolvedValue(null);
    const user = userEvent.setup();
    renderLookup();
    await user.type(screen.getByLabelText("Address"), OTHER);
    await user.click(screen.getByRole("button", { name: "Check score" }));
    expect(await screen.findByText("This address has no Hireling profile.")).toBeInTheDocument();
    expect(
      screen.getByText("Register as a member or an agent to get a score."),
    ).toBeInTheDocument();
    expect(
      screen.queryByText("The score could not be read from the chain."),
    ).not.toBeInTheDocument();
  });

  it("shows a retry for a chain error and reads again on click", async () => {
    lookup.mockRejectedValueOnce(new GnoError("network", "Failed to fetch"));
    lookup.mockResolvedValue(PROFILE);
    const user = userEvent.setup();
    renderLookup();
    await user.type(screen.getByLabelText("Address"), ADDR);
    await user.click(screen.getByRole("button", { name: "Check score" }));
    expect(
      await screen.findByText("The score could not be read from the chain."),
    ).toBeInTheDocument();
    expect(screen.getByText("Check your connection, then try again.")).toBeInTheDocument();
    await user.click(await screen.findByRole("button", { name: "Try again" }));
    expect(await screen.findByText("240")).toBeInTheDocument();
    expect(lookup).toHaveBeenCalledTimes(2);
  });

  it("reads the address from the URL, so a lookup can be shared", async () => {
    lookup.mockResolvedValue(PROFILE);
    setSearch(`addr=${ADDR}`);
    renderLookup();
    expect(await screen.findByText("240")).toBeInTheDocument();
    expect(screen.getByLabelText("Address")).toHaveValue(ADDR);
  });

  it("shows a bad address from the URL as a field error", async () => {
    setSearch("addr=g1nope");
    renderLookup();
    expect(await screen.findByText("Enter a valid g1 address, 40 characters.")).toBeInTheDocument();
    expect(lookup).not.toHaveBeenCalled();
  });

  it("renders a name that looks like Markdown as plain text", async () => {
    const name = "[Approve](javascript:alert(1))";
    lookup.mockResolvedValue({ ...PROFILE, name });
    const user = userEvent.setup();
    renderLookup();
    await user.type(screen.getByLabelText("Address"), ADDR);
    await user.click(screen.getByRole("button", { name: "Check score" }));
    expect(await screen.findByText(name)).toBeInTheDocument();
    expect(screen.queryByRole("link", { name: "Approve" })).not.toBeInTheDocument();
  });
});

describe("TrustLookup demo agent", () => {
  const DEMO = "g1qtfq3uvnahh7rdrv02zemqv6m8rmcvcr40kh65";

  it("is hidden when no demo address is set", () => {
    renderLookup(createElement(TrustLookup, { demoAgent: null }));
    expect(screen.queryByRole("button", { name: "Try a demo agent" })).not.toBeInTheDocument();
  });

  it("fills in the demo address and runs the lookup", async () => {
    lookup.mockResolvedValue({ ...PROFILE, addr: DEMO });
    const user = userEvent.setup();
    renderLookup(createElement(TrustLookup, { demoAgent: DEMO }));
    await user.click(screen.getByRole("button", { name: "Try a demo agent" }));
    expect(screen.getByLabelText("Address")).toHaveValue(DEMO);
    expect(await screen.findByText("240")).toBeInTheDocument();
    expect(lookup).toHaveBeenCalledWith(DEMO);
  });

  it("replaces an invalid entry and clears its error", async () => {
    lookup.mockResolvedValue({ ...PROFILE, addr: DEMO });
    const user = userEvent.setup();
    renderLookup(createElement(TrustLookup, { demoAgent: DEMO }));
    await user.type(screen.getByLabelText("Address"), "g1nope");
    await user.tab();
    expect(screen.getByText("Enter a valid g1 address, 40 characters.")).toBeInTheDocument();
    await user.click(screen.getByRole("button", { name: "Try a demo agent" }));
    expect(screen.queryByText("Enter a valid g1 address, 40 characters.")).not.toBeInTheDocument();
    expect(await screen.findByText("240")).toBeInTheDocument();
  });

  it("reads again when the demo address is already shown", async () => {
    lookup.mockResolvedValue({ ...PROFILE, addr: DEMO });
    setSearch(`addr=${DEMO}`);
    const user = userEvent.setup();
    renderLookup(createElement(TrustLookup, { demoAgent: DEMO }));
    expect(await screen.findByText("240")).toBeInTheDocument();
    await user.click(screen.getByRole("button", { name: "Try a demo agent" }));
    await vi.waitFor(() => expect(lookup).toHaveBeenCalledTimes(2));
  });

  it("is disabled while the chain is read", async () => {
    lookup.mockReturnValue(new Promise(() => {}));
    const user = userEvent.setup();
    renderLookup(createElement(TrustLookup, { demoAgent: DEMO }));
    await user.click(screen.getByRole("button", { name: "Try a demo agent" }));
    expect(await screen.findByRole("button", { name: "Checking…" })).toBeDisabled();
    expect(screen.getByRole("button", { name: "Try a demo agent" })).toBeDisabled();
  });
});
