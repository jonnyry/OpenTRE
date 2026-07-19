import React from "react";
import { describe, it, expect, vi, beforeEach } from "vitest";
import { render, screen, fireEvent, waitFor, act } from "../../test-utils";
import { ConfirmDeleteResource } from "./ConfirmDeleteResource";
import { Resource } from "../../models/resource";
import { ResourceType } from "../../models/resourceType";

// Mock the API hook
const mockApiCall = vi.fn();
vi.mock("../../hooks/useAuthApiCall", () => ({
  useAuthApiCall: () => mockApiCall,
  HttpMethod: { Delete: "DELETE" },
  ResultType: { JSON: "JSON" },
}));

// Mock addUpdateOperation function
const mockAddUpdateOperation = vi.fn();

vi.mock("../shared/notifications/operationsSlice", () => ({
  addUpdateOperation: (...args: unknown[]) => mockAddUpdateOperation(...args),
  default: (state: { items: unknown[] } = { items: [] }) => state
}));

// Mock ExceptionLayout
vi.mock("./ExceptionLayout", () => {
  const ExceptionLayout = ({ e }: any) => (
    <div data-testid="exception-layout">
      Error: {e.userMessage || e.message}
    </div>
  );
  ExceptionLayout.displayName = 'ExceptionLayout';
  return { ExceptionLayout };
});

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

const mockWorkspaceContext = {
  costs: [],
  workspace: {
    ...mockResource,
    workspaceURL: "https://workspace.example.com",
  },
  workspaceApplicationIdURI: "test-app-id-uri",
  roles: ["workspace_researcher"],
  setCosts: vi.fn(),
  setRoles: vi.fn(),
  setWorkspace: vi.fn(),
};

const renderWithContext = (component: React.ReactElement) => {
  return render(component, { workspaceContext: mockWorkspaceContext } as any);
};

describe("ConfirmDeleteResource Component", () => {
  const mockOnDismiss = vi.fn();

  beforeEach(() => {
    vi.clearAllMocks();
    mockAddUpdateOperation.mockReturnValue({ type: "operations/addUpdateOperation", payload: {} });
  });

  it("renders dialog with correct title and message", () => {
    renderWithContext(
      <ConfirmDeleteResource resource={mockResource} onDismiss={mockOnDismiss} />
    );

    expect(screen.getByRole("dialog")).toBeInTheDocument();
    expect(screen.getByText("Delete Resource?")).toBeInTheDocument();
    expect(
      screen.getByText("Are you sure you want to permanently delete Test Resource?")
    ).toBeInTheDocument();
  });

  it("renders delete and cancel buttons", () => {
    renderWithContext(
      <ConfirmDeleteResource resource={mockResource} onDismiss={mockOnDismiss} />
    );

    expect(screen.getByRole("button", { name: "Delete" })).toBeInTheDocument();
    expect(screen.getByRole("button", { name: "Cancel" })).toBeInTheDocument();
  });

  it("calls onDismiss when cancel button is clicked", async () => {
    renderWithContext(
      <ConfirmDeleteResource resource={mockResource} onDismiss={mockOnDismiss} />
    );

    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Cancel" }));
    });
    expect(mockOnDismiss).toHaveBeenCalledTimes(1);
  });

  it("calls onDismiss when close button is clicked", async () => {
    renderWithContext(
      <ConfirmDeleteResource resource={mockResource} onDismiss={mockOnDismiss} />
    );

    // The modal's header close (X) button is rendered first, before Cancel/Delete
    const closeButton = screen.getAllByRole("button")[0];
    await act(async () => {
      fireEvent.click(closeButton);
    });
    expect(mockOnDismiss).toHaveBeenCalledTimes(1);
  });

  it("shows spinner while deletion is in progress", async () => {
    // Mock API call to never resolve to keep loading state
    mockApiCall.mockImplementation(() => new Promise(() => { }));

    renderWithContext(
      <ConfirmDeleteResource resource={mockResource} onDismiss={mockOnDismiss} />
    );

    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Delete" }));
    });

    await waitFor(() => {
      expect(screen.getByText("Sending request...")).toBeInTheDocument();
    });

    expect(screen.queryByRole("button", { name: "Delete" })).not.toBeInTheDocument();
    expect(screen.queryByRole("button", { name: "Cancel" })).not.toBeInTheDocument();
  });

  it("calls API delete and dispatches operation on successful deletion", async () => {
    const mockOperation = { id: "test-operation-id", resourceId: "test-resource-id" };
    mockApiCall.mockResolvedValue({ operation: mockOperation });

    renderWithContext(
      <ConfirmDeleteResource resource={mockResource} onDismiss={mockOnDismiss} />
    );

    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Delete" }));
    });

    await waitFor(() => {
      expect(mockApiCall).toHaveBeenCalledWith(
        "/workspaces/test-resource-id",
        "DELETE",
        undefined, // not a workspace service, so no auth
        undefined,
        "JSON"
      );
    });

    expect(mockAddUpdateOperation).toHaveBeenCalledWith(mockOperation);
    expect(mockOnDismiss).toHaveBeenCalledTimes(1);
  });

  it("uses workspace auth for workspace service resources", async () => {
    const workspaceServiceResource = {
      ...mockResource,
      resourceType: ResourceType.WorkspaceService,
    };

    const mockOperation = { id: "test-operation-id", resourceId: "test-resource-id" };
    mockApiCall.mockResolvedValue({ operation: mockOperation });

    renderWithContext(
      <ConfirmDeleteResource
        resource={workspaceServiceResource}
        onDismiss={mockOnDismiss}
      />
    );

    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Delete" }));
    });

    await waitFor(() => {
      expect(mockApiCall).toHaveBeenCalledWith(
        "/workspaces/test-resource-id",
        "DELETE",
        "test-app-id-uri", // should use workspace auth
        undefined,
        "JSON"
      );
    });
  });

  it("uses workspace auth for user resource resources", async () => {
    const userResource = {
      ...mockResource,
      resourceType: ResourceType.UserResource,
    };

    const mockOperation = { id: "test-operation-id", resourceId: "test-resource-id" };
    mockApiCall.mockResolvedValue({ operation: mockOperation });

    renderWithContext(
      <ConfirmDeleteResource resource={userResource} onDismiss={mockOnDismiss} />
    );

    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Delete" }));
    });

    await waitFor(() => {
      expect(mockApiCall).toHaveBeenCalledWith(
        "/workspaces/test-resource-id",
        "DELETE",
        "test-app-id-uri", // should use workspace auth
        undefined,
        "JSON"
      );
    });
  });

  it("shows error when deletion fails", async () => {
    const errorMessage = "Failed to delete resource";
    mockApiCall.mockRejectedValue(new Error("Network error"));

    renderWithContext(
      <ConfirmDeleteResource resource={mockResource} onDismiss={mockOnDismiss} />
    );

    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Delete" }));
    });

    await waitFor(() => {
      expect(screen.getByTestId("exception-layout")).toBeInTheDocument();
    });

    expect(screen.getByTestId("exception-layout")).toHaveTextContent(
      "Error: " + errorMessage
    );
  });

  it("does not call onDismiss when deletion fails", async () => {
    mockApiCall.mockRejectedValue(new Error("Network error"));

    renderWithContext(
      <ConfirmDeleteResource resource={mockResource} onDismiss={mockOnDismiss} />
    );

    await act(async () => {
      fireEvent.click(screen.getByRole("button", { name: "Delete" }));
    });

    await waitFor(() => {
      expect(screen.getByTestId("exception-layout")).toBeInTheDocument();
    });

    expect(mockOnDismiss).not.toHaveBeenCalled();
  });
});
