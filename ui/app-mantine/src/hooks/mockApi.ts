// Dev-only mock API used when VITE_MOCK_MODE=true (see useAuthApiCall.ts).
// Lets the app render with fake data for visual QA, without a real Azure AD
// tenant or TRE backend. Never used in a real build/deploy.
import { HttpMethod } from "./useAuthApiCall";

const mockUser = {
  name: "Test User",
  id: "test-user-id",
  email: "test.user@example.com",
  roleAssignments: [],
  roles: [],
};

const mockWorkspace = {
  id: "ws-1",
  resourcePath: "/workspaces/ws-1",
  resourceVersion: 1,
  resourceType: "workspace",
  templateName: "tre-workspace-base",
  templateVersion: "2.2.0",
  availableUpgrades: [],
  deploymentStatus: "deployed",
  updatedWhen: Date.now() / 1000,
  isEnabled: true,
  user: mockUser,
  history: [],
  _etag: "mock-etag",
  properties: {
    display_name: "Cardiac Research Workspace",
    description: "A demo workspace for visual QA of the new UI.",
    overview: "This workspace is a **mock** fixture used to review the Mantine-based UI without a live TRE backend.",
    scope_id: "api://mock-scope",
    create_aad_groups: true,
  },
  workspaceURL: "https://mock-workspace.example.com",
};

const mockWorkspace2 = {
  ...mockWorkspace,
  id: "ws-2",
  resourcePath: "/workspaces/ws-2",
  properties: {
    ...mockWorkspace.properties,
    display_name: "Genomics Sandbox",
    description: "A second demo workspace, currently deploying.",
    scope_id: "",
  },
  deploymentStatus: "deploying",
};

const mockWorkspaceService = {
  id: "wss-1",
  resourcePath: "/workspaces/ws-1/workspace-services/wss-1",
  resourceVersion: 1,
  resourceType: "workspace-service",
  templateName: "tre-service-guacamole",
  templateVersion: "1.0.0",
  availableUpgrades: [],
  deploymentStatus: "deployed",
  updatedWhen: Date.now() / 1000,
  isEnabled: true,
  user: mockUser,
  history: [],
  _etag: "mock-etag",
  properties: {
    display_name: "Remote Desktop Service",
    description: "Guacamole remote desktop gateway.",
    overview: "",
  },
  workspaceId: "ws-1",
};

const mockUserResource = {
  id: "ur-1",
  resourcePath:
    "/workspaces/ws-1/workspace-services/wss-1/user-resources/ur-1",
  resourceVersion: 1,
  resourceType: "user-resource",
  templateName: "tre-service-guacamole-vm",
  templateVersion: "1.0.0",
  availableUpgrades: [],
  deploymentStatus: "deployed",
  updatedWhen: Date.now() / 1000,
  isEnabled: true,
  user: mockUser,
  history: [],
  _etag: "mock-etag",
  properties: {
    display_name: "My Research VM",
    description: "A Windows 11 research desktop.",
    connection_uri: "https://mock-workspace.example.com/vm",
    is_exposed_externally: true,
  },
  azureStatus: { powerState: "VM running" },
};

const mockSharedService = {
  id: "ss-1",
  resourcePath: "/shared-services/ss-1",
  resourceVersion: 1,
  resourceType: "shared-service",
  templateName: "tre-shared-service-gitea",
  templateVersion: "1.0.0",
  availableUpgrades: [],
  deploymentStatus: "deployed",
  updatedWhen: Date.now() / 1000,
  isEnabled: true,
  user: mockUser,
  history: [],
  _etag: "mock-etag",
  properties: {
    display_name: "Gitea",
    description: "Shared git service for all workspaces.",
    overview: "",
  },
};

const mockOperation = {
  id: "op-1",
  resourceId: "ws-1",
  resourcePath: "/workspaces/ws-1",
  resourceVersion: 1,
  status: "deployed",
  action: "install",
  message: "Successfully deployed",
  createdWhen: Date.now() / 1000,
  updatedWhen: Date.now() / 1000,
  user: mockUser,
  steps: [
    {
      id: "step-1",
      templateStepId: "main",
      stepTitle: "Deploy workspace",
      resourceId: "ws-1",
      resourceTemplateName: "tre-workspace-base",
      resourceType: "workspace",
      status: "deployed",
      message: "Deployment succeeded",
      updatedWhen: Date.now() / 1000,
    },
  ],
};

const mockResourceTemplate = {
  id: "tpl-1",
  name: "tre-workspace-base",
  type: "object",
  description: "Base workspace template (mock)",
  version: "2.2.0",
  title: "Base Workspace",
  resourceType: "workspace",
  current: true,
  system_properties: {},
  actions: [],
  customActions: [{ name: "sample-action", description: "A sample custom action" }],
  required: ["display_name", "description"],
  uiSchema: {},
  pipeline: {},
  properties: {
    display_name: { type: "string", title: "Display name" },
    description: { type: "string", title: "Description" },
    overview: { type: "string", title: "Overview" },
    address_space_size: {
      type: "string",
      title: "Address space size",
      enum: ["small", "medium", "large"],
      default: "small",
    },
  },
};

const jsonResp = (body: any) => Promise.resolve(body);

const airlockRequest = {
  id: "air-1",
  resourceVersion: 1,
  workspaceId: "ws-1",
  status: "draft",
  type: "import",
  title: "Reference dataset import",
  businessJustification: "Bringing in a reference dataset for analysis.",
  createdWhen: Date.now() / 1000,
  updatedWhen: Date.now() / 1000,
  createdBy: mockUser,
  updatedBy: mockUser,
  history: [],
  reviews: [],
  reviewUserResources: {},
  files: [],
  allowedUserActions: ["cancel"],
};

export const getMockResponse = (
  endpoint: string,
  method: HttpMethod,
): Promise<any> => {
  const path = endpoint.replace(/^\/+/, "");
  const parts = path.split("?")[0].split("/");

  // workspaces list / create
  if (path === "workspaces" && method === HttpMethod.Get) {
    return jsonResp({ workspaces: [mockWorkspace, mockWorkspace2] });
  }
  if (path === "workspaces" && method === HttpMethod.Post) {
    return jsonResp({ operation: mockOperation });
  }

  // workspaces/{id}/scopeid
  if (parts[0] === "workspaces" && parts[2] === "scopeid") {
    return jsonResp({ workspaceAuth: { scopeId: "api://mock-scope" } });
  }

  // workspaces/{id}/workspace-services
  if (parts[0] === "workspaces" && parts[2] === "workspace-services" && !parts[3]) {
    return jsonResp({ workspaceServices: [mockWorkspaceService] });
  }
  // workspaces/{id}/workspace-services/{id}/user-resources
  if (parts.includes("user-resources") && method === HttpMethod.Get && parts.length === 5) {
    return jsonResp({ userResources: [mockUserResource] });
  }

  // workspaces/{id}/costs or top-level costs
  if (parts[parts.length - 1] === "costs") {
    return jsonResp({
      costs: [],
      workspaces: [],
      shared_services: [],
      workspace_services: [],
    });
  }

  // workspaces/{id}
  if (parts[0] === "workspaces" && parts.length === 2) {
    const ws = parts[1] === "ws-2" ? mockWorkspace2 : mockWorkspace;
    return jsonResp({ workspace: ws });
  }

  // workspaces/{id}/users
  if (parts.includes("users") && method === HttpMethod.Get) {
    return jsonResp({
      users: [
        {
          id: "user-1",
          displayName: "Ada Lovelace",
          userPrincipalName: "ada@example.com",
          roles: [{ id: "owner", displayName: "Workspace Owner", type: "app" }],
        },
        {
          id: "user-2",
          displayName: "Alan Turing",
          userPrincipalName: "alan@example.com",
          roles: [{ id: "researcher", displayName: "Researcher", type: "app" }],
        },
      ],
    });
  }
  if (parts.includes("assignable-users")) {
    return jsonResp({
      users: [
        { id: "user-3", displayName: "Grace Hopper", userPrincipalName: "grace@example.com" },
      ],
    });
  }

  // shared-services
  if (path === "shared-services") {
    return jsonResp({ sharedServices: [mockSharedService] });
  }
  if (parts[0] === "shared-services" && parts.length === 2) {
    return jsonResp({ sharedService: mockSharedService });
  }

  // templates (list + single)
  if (path.endsWith("-templates")) {
    return jsonResp({
      templates: [
        { id: "tpl-1", name: mockResourceTemplate.name, title: mockResourceTemplate.title, description: mockResourceTemplate.description },
      ],
    });
  }
  if (parts.some((p) => p.endsWith("-templates"))) {
    return jsonResp(mockResourceTemplate);
  }

  // operations (notifications)
  if (path === "operations") {
    return jsonResp({ operations: [mockOperation] });
  }

  // top-level cross-workspace airlock requests list (RequestsList.tsx): a bare array
  if (parts[0] === "requests") {
    return jsonResp([{ ...airlockRequest }]);
  }

  // workspace-scoped airlock requests (Airlock.tsx): wrapped, with per-item actions
  if (parts.includes("requests")) {
    if (method === HttpMethod.Get && !parts.some((p) => p.startsWith("air-"))) {
      return jsonResp({
        airlockRequests: [
          { airlockRequest, allowedUserActions: ["cancel"] },
        ],
      });
    }
    return jsonResp({ airlockRequest });
  }

  // metadata / health (footer)
  if (path === ".metadata") {
    return jsonResp({ api_version: "0.0.0-mock" });
  }
  if (path === "health") {
    return jsonResp({ services: [{ service: "Cosmos DB", status: "OK" }] });
  }

  // generic action invocation
  if (path.includes("invoke-action")) {
    return jsonResp({ operation: mockOperation });
  }

  // fallback: return an empty-but-valid shape so components don't crash
  console.warn("[mock-mode] No canned response for", method, endpoint);
  return jsonResp({});
};
