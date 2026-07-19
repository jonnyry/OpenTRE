import React from "react";
import { describe, it, expect, vi, beforeEach, beforeAll } from "vitest";
import { render, screen, fireEvent, waitFor } from "../../test-utils";
import { UserMenu } from "./UserMenu";

// The global ResizeObserver mock in setupTests.ts wraps an arrow function,
// which cannot be used with `new`. Mantine's Menu positions its dropdown via
// floating-ui, which does `new ResizeObserver(...)`, so it needs a real
// constructor here.
beforeAll(() => {
  global.ResizeObserver = class {
    observe() {}
    unobserve() {}
    disconnect() {}
  };
});

// Mock MSAL
const mockLogout = vi.fn();
const mockAccount = {
  name: "Test User",
  username: "test@example.com",
  homeAccountId: "test-home-account-id",
  environment: "test-environment",
  tenantId: "test-tenant-id",
  localAccountId: "test-local-account-id",
};
let mockAccounts = [mockAccount];
let mockCurrentAccount: typeof mockAccount | null = mockAccount;

vi.mock("@azure/msal-react", () => ({
  MsalProvider: ({ children }: { children: React.ReactNode }) => (
    <>{children}</>
  ),
  useMsal: () => ({
    instance: {
      logout: mockLogout,
    },
    accounts: mockAccounts,
  }),
  useAccount: () => mockCurrentAccount,
}));

describe("UserMenu Component", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    mockAccounts = [mockAccount];
    mockCurrentAccount = mockAccount;
  });

  it("renders the menu trigger with avatar initials and name", () => {
    render(<UserMenu />);

    expect(screen.getByText("TU")).toBeInTheDocument();
    expect(screen.getByText("Test User")).toBeInTheDocument();
  });

  it("has correct CSS class on the trigger button", () => {
    render(<UserMenu />);

    const button = screen.getByRole("button");
    expect(button).toHaveClass("tre-user-menu");
  });

  it("opens the dropdown and shows the logout item when clicked", async () => {
    render(<UserMenu />);

    const button = screen.getByRole("button");
    fireEvent.click(button);

    await waitFor(() => {
      expect(screen.getByRole("menu")).toBeInTheDocument();
      expect(screen.getByRole("menuitem", { name: "Logout" })).toBeInTheDocument();
    });
  });

  it("calls logout when the logout menu item is clicked", async () => {
    render(<UserMenu />);

    fireEvent.click(screen.getByRole("button"));

    const logoutItem = await screen.findByRole("menuitem", { name: "Logout" });
    fireEvent.click(logoutItem);

    expect(mockLogout).toHaveBeenCalledTimes(1);
  });

  it("shows '?' as the avatar fallback when there is no account", () => {
    mockAccounts = [];
    mockCurrentAccount = null;

    render(<UserMenu />);

    expect(screen.getByText("?")).toBeInTheDocument();
  });

  it("handles no account gracefully while still rendering the trigger", () => {
    mockAccounts = [];
    mockCurrentAccount = null;

    render(<UserMenu />);

    expect(screen.getByRole("button")).toBeInTheDocument();
  });
});
