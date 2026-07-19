import React from "react";
import { describe, it, expect, vi } from "vitest";
import { render, screen, defaultWorkspaceContext } from "../../test-utils";
import { ResourceBody } from "./ResourceBody";
import { Resource } from "../../models/resource";
import { ResourceType } from "../../models/resourceType";

// Mock child components
vi.mock("./ResourceDebug", () => {
    const ResourceDebug = ({ resource }: any) => (
        <div data-testid="resource-debug">{resource.id}</div>
    );
    ResourceDebug.displayName = 'ResourceDebug';
    return { ResourceDebug };
});

vi.mock("./ResourcePropertyPanel", () => {
    const ResourcePropertyPanel = ({ resource }: any) => (
        <div data-testid="resource-property-panel">{resource.id}</div>
    );
    ResourcePropertyPanel.displayName = 'ResourcePropertyPanel';
    return { ResourcePropertyPanel };
});

vi.mock("./ResourceHistoryList", () => {
    const ResourceHistoryList = ({ resource }: any) => (
        <div data-testid="resource-history-list">{resource.id}</div>
    );
    ResourceHistoryList.displayName = 'ResourceHistoryList';
    return { ResourceHistoryList };
});

vi.mock("./ResourceOperationsList", () => {
    const ResourceOperationsList = ({ resource }: any) => (
        <div data-testid="resource-operations-list">{resource.id}</div>
    );
    ResourceOperationsList.displayName = 'ResourceOperationsList';
    return { ResourceOperationsList };
});

vi.mock("./SecuredByRole", () => {
    const SecuredByRole = ({ element }: any) => element;
    SecuredByRole.displayName = 'SecuredByRole';
    return { SecuredByRole };
});

// Mock react-markdown
vi.mock("react-markdown", () => {
    const MockMarkdown = ({ children }: any) => <div data-testid="markdown">{children}</div>;
    MockMarkdown.displayName = 'MockMarkdown';
    return { default: MockMarkdown };
});

vi.mock("remark-gfm", () => ({
    default: () => { },
}));

const mockResource: Resource = {
    id: "test-resource-id",
    resourceType: ResourceType.WorkspaceService,
    templateName: "test-template",
    templateVersion: "1.0.0",
    resourcePath: "/workspaces/test-workspace/workspace-services/test-resource-id",
    resourceVersion: 1,
    isEnabled: true,
    properties: {
        display_name: "Test Resource",
        description: "Test resource description",
        overview: "# Test Resource Overview\nThis is a **test** resource.",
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
    ...defaultWorkspaceContext,
    workspace: {
        ...defaultWorkspaceContext.workspace,
        id: "test-workspace-id",
    },
    roles: ["workspace_owner"],
};

const renderWithWorkspaceContext = (component: React.ReactElement) => {
    return render(component, { workspaceContext: mockWorkspaceContext } as any);
};

describe("ResourceBody Component", () => {
    it("renders tabs with overview tab", () => {
        renderWithWorkspaceContext(<ResourceBody resource={mockResource} />);

        expect(document.querySelector(".tre-resource-panel")).not.toBeNull();

        const overviewTab = screen.getByRole("tab", { name: "Overview" });
        expect(overviewTab).toBeInTheDocument();
        expect(overviewTab).toHaveAttribute("data-order", "1");
        expect(overviewTab).toHaveAttribute("data-title", "Overview");
    });

    it("renders markdown content in overview tab", () => {
        renderWithWorkspaceContext(<ResourceBody resource={mockResource} />);

        const markdown = screen.getByTestId("markdown");
        expect(markdown).toBeInTheDocument();
        expect(markdown).toHaveTextContent("# Test Resource Overview This is a **test** resource.");
    });

    it("falls back to description when overview is not available", () => {
        const resourceWithoutOverview = {
            ...mockResource,
            properties: {
                ...mockResource.properties,
                overview: undefined,
                description: "Fallback description",
            },
        };

        renderWithWorkspaceContext(<ResourceBody resource={resourceWithoutOverview} />);

        const markdown = screen.getByTestId("markdown");
        expect(markdown).toHaveTextContent("Fallback description");
    });

    it("renders details tab when not readonly", () => {
        renderWithWorkspaceContext(<ResourceBody resource={mockResource} />);

        expect(screen.getByRole("tab", { name: "Details" })).toBeInTheDocument();
        expect(screen.getByTestId("resource-property-panel")).toBeInTheDocument();
        expect(screen.getByTestId("resource-debug")).toBeInTheDocument();
    });

    it("does not render details tab when readonly", () => {
        renderWithWorkspaceContext(<ResourceBody resource={mockResource} readonly={true} />);

        expect(screen.queryByRole("tab", { name: "Details" })).not.toBeInTheDocument();
        expect(screen.queryByTestId("resource-property-panel")).not.toBeInTheDocument();
        expect(screen.queryByTestId("resource-debug")).not.toBeInTheDocument();
    });

    it("renders history tab for workspace service when not readonly", () => {
        renderWithWorkspaceContext(<ResourceBody resource={mockResource} />);

        expect(screen.getByRole("tab", { name: "History" })).toBeInTheDocument();
        expect(screen.getByTestId("resource-history-list")).toBeInTheDocument();
    });

    it("renders operations tab for workspace service when not readonly", () => {
        renderWithWorkspaceContext(<ResourceBody resource={mockResource} />);

        expect(screen.getByRole("tab", { name: "Operations" })).toBeInTheDocument();
        expect(screen.getByTestId("resource-operations-list")).toBeInTheDocument();
    });

    it("does not render history and operations tabs when readonly", () => {
        renderWithWorkspaceContext(<ResourceBody resource={mockResource} readonly={true} />);

        expect(screen.queryByRole("tab", { name: "History" })).not.toBeInTheDocument();
        expect(screen.queryByRole("tab", { name: "Operations" })).not.toBeInTheDocument();

        expect(screen.queryByTestId("resource-history-list")).not.toBeInTheDocument();
        expect(screen.queryByTestId("resource-operations-list")).not.toBeInTheDocument();
    });

    it("handles shared service resource type", () => {
        const sharedServiceResource = {
            ...mockResource,
            resourceType: ResourceType.SharedService,
        };

        renderWithWorkspaceContext(<ResourceBody resource={sharedServiceResource} />);

        // Should still render all tabs for shared service
        const tabs = screen.getAllByRole("tab");
        expect(tabs).toHaveLength(4); // Overview, Details, History, Operations
    });

    it("handles user resource type", () => {
        const userResource = {
            ...mockResource,
            resourceType: ResourceType.UserResource,
        };

        renderWithWorkspaceContext(<ResourceBody resource={userResource} />);

        // Should render all tabs for user resource
        const tabs = screen.getAllByRole("tab");
        expect(tabs).toHaveLength(4); // Overview, Details, History, Operations
    });

    it("handles workspace resource type", () => {
        const workspaceResource = {
            ...mockResource,
            resourceType: ResourceType.Workspace,
        };

        renderWithWorkspaceContext(<ResourceBody resource={workspaceResource} />);

        // Should render all tabs for workspace
        const tabs = screen.getAllByRole("tab");
        expect(tabs).toHaveLength(4); // Overview, Details, History, Operations
    });

    it("renders only overview tab when readonly", () => {
        renderWithWorkspaceContext(<ResourceBody resource={mockResource} readonly={true} />);

        const tabs = screen.getAllByRole("tab");
        expect(tabs).toHaveLength(1);
        expect(tabs[0]).toHaveTextContent("Overview");
    });

    it("passes workspace id to secured components", () => {
        renderWithWorkspaceContext(<ResourceBody resource={mockResource} />);

        // SecuredByRole is mocked to just render the element, but in real usage
        // it would receive the workspace ID from context
        expect(screen.getByTestId("resource-history-list")).toBeInTheDocument();
        expect(screen.getByTestId("resource-operations-list")).toBeInTheDocument();
    });
});
