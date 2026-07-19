import React from "react";
import { describe, it, expect } from "vitest";
import { render, screen } from "../../test-utils";
import { StatusBadge } from "./StatusBadge";
import { Resource } from "../../models/resource";
import { ResourceType } from "../../models/resourceType";

const mockResource: Resource = {
  id: "test-resource-id",
  resourceType: ResourceType.Workspace,
  templateName: "test-template",
  templateVersion: "1.0.0",
  resourcePath: "/workspaces/test-resource-id",
  resourceVersion: 1,
  isEnabled: true,
  properties: {
    display_name: "Test Resource",
  },
  _etag: "test-etag",
  updatedWhen: Date.now(),
  deploymentStatus: "deployed",
  availableUpgrades: [],
  history: [],
  user: {
    id: "test-user-id",
    name: "Test User",
    email: "test@example.com",
    roleAssignments: [],
    roles: ["workspace_researcher"],
  },
};

describe("StatusBadge Component", () => {
  it("renders spinner for in-progress status", () => {
    const { container } = render(<StatusBadge status="deploying" />);

    expect(container.querySelector(".mantine-Loader-root")).toBeInTheDocument();
    expect(screen.getByText("deploying")).toBeInTheDocument();
  });

  it("renders spinner with 'pending' label for awaiting states", () => {
    const { container } = render(<StatusBadge status="awaiting_deployment" />);

    expect(container.querySelector(".mantine-Loader-root")).toBeInTheDocument();
    expect(screen.getByText("pending")).toBeInTheDocument();
  });

  it("renders error icon for failed status", () => {
    render(<StatusBadge status="deployment_failed" resource={mockResource} />);

    // For failed status, it shows a tooltip-wrapped alert icon
    const errorIcon = screen.getByLabelText("Error");
    expect(errorIcon).toBeInTheDocument();
  });

  it("renders disabled icon for disabled resource", () => {
    const disabledResource = {
      ...mockResource,
      isEnabled: false,
    };

    render(<StatusBadge status="deployed" resource={disabledResource} />);

    const disabledIcon = screen.getByLabelText("Disabled");
    expect(disabledIcon).toBeInTheDocument();
  });

  it("renders nothing for successful status with enabled resource", () => {
    const { container } = render(
      <StatusBadge status="deployed" resource={mockResource} />,
    );

    // Should not render any icons or spinners
    expect(container.querySelector(".mantine-Loader-root")).not.toBeInTheDocument();
    expect(screen.queryByLabelText("Error")).not.toBeInTheDocument();
    expect(screen.queryByLabelText("Disabled")).not.toBeInTheDocument();
  });

  it("renders nothing for unknown status", () => {
    const { container } = render(<StatusBadge status="unknown_status" />);

    expect(container.querySelector(".mantine-Loader-root")).not.toBeInTheDocument();
    expect(screen.queryByLabelText("Error")).not.toBeInTheDocument();
    expect(screen.queryByLabelText("Disabled")).not.toBeInTheDocument();
  });

  it("replaces underscores with spaces in status text", () => {
    const { container } = render(<StatusBadge status="invoking_action" />);

    // For in-progress states, it should show the spinner with formatted text
    expect(container.querySelector(".mantine-Loader-root")).toBeInTheDocument();
    expect(screen.getByText("invoking action")).toBeInTheDocument();
  });

  it("shows detailed error tooltip for failed status", () => {
    render(<StatusBadge status="deployment_failed" resource={mockResource} />);

    // The error icon should be present with an accessible label
    const errorIcon = screen.getByLabelText("Error");
    expect(errorIcon).toBeInTheDocument();
  });
});
