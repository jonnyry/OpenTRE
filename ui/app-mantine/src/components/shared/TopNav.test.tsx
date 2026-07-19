import React from "react";
import { describe, it, expect, vi } from "vitest";
import { render, screen } from "../../test-utils";
import { TopNav } from "./TopNav";

// Mock child components
vi.mock("./UserMenu", () => {
  const UserMenu = () => <div data-testid="user-menu">User Menu</div>;
  UserMenu.displayName = 'UserMenu';
  return { UserMenu };
});

vi.mock("./notifications/NotificationPanel", () => {
  const NotificationPanel = () => <div data-testid="notification-panel">Notifications</div>;
  NotificationPanel.displayName = 'NotificationPanel';
  return { NotificationPanel };
});

// Mock config.json
vi.mock("../../config.json", () => ({
  default: {
    uiSiteName: "Test TRE Environment"
  }
}));

describe("TopNav Component", () => {
  it("renders the navigation bar with all components", () => {
    const { container } = render(<TopNav />);

    // Check if site icon is rendered
    expect(container.querySelector("svg")).toBeInTheDocument();

    // Check if custom site name is displayed
    expect(screen.getByText("Test TRE Environment")).toBeInTheDocument();

    // Check if child components are rendered
    expect(screen.getByTestId("notification-panel")).toBeInTheDocument();
    expect(screen.getByTestId("user-menu")).toBeInTheDocument();
  });

  it("renders home link that navigates to root", () => {
    render(<TopNav />);

    const homeLink = screen.getByRole("link");
    expect(homeLink).toHaveAttribute("href", "/");
    expect(homeLink).toHaveClass("tre-home-link");
  });

  it("renders the home link before the notifications and user menu", () => {
    const { container } = render(<TopNav />);

    const homeLink = screen.getByRole("link");
    const notificationPanel = screen.getByTestId("notification-panel");
    const userMenu = screen.getByTestId("user-menu");

    expect(
      homeLink.compareDocumentPosition(notificationPanel) &
        Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    expect(
      notificationPanel.compareDocumentPosition(userMenu) &
        Node.DOCUMENT_POSITION_FOLLOWING,
    ).toBeTruthy();
    expect(container.firstChild).toBeInTheDocument();
  });

  it("renders site name as h5 with inline display", () => {
    render(<TopNav />);

    const heading = screen.getByRole("heading", { level: 5 });
    expect(heading).toHaveTextContent("Test TRE Environment");
  });
});
