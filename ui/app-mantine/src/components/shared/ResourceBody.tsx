import React, { useContext } from "react";
import { ResourceDebug } from "../shared/ResourceDebug";
import { Tabs } from "@mantine/core";
import { ResourcePropertyPanel } from "../shared/ResourcePropertyPanel";
import { Resource } from "../../models/resource";
import { ResourceHistoryList } from "../shared/ResourceHistoryList";
import { ResourceOperationsList } from "../shared/ResourceOperationsList";
import ReactMarkdown from "react-markdown";
import remarkGfm from "remark-gfm";
import { RoleName, WorkspaceRoleName } from "../../models/roleNames";
import { ResourceType } from "../../models/resourceType";
import { SecuredByRole } from "./SecuredByRole";
import { WorkspaceContext } from "../../contexts/WorkspaceContext";

interface ResourceBodyProps {
  resource: Resource;
  readonly?: boolean;
}

export const ResourceBody: React.FunctionComponent<ResourceBodyProps> = (
  props: ResourceBodyProps,
) => {
  const workspaceCtx = useContext(WorkspaceContext);

  const operationsRolesByResourceType = {
    [ResourceType.Workspace]: [
      RoleName.TREAdmin,
      WorkspaceRoleName.WorkspaceOwner,
    ],
    [ResourceType.SharedService]: [RoleName.TREAdmin],
    [ResourceType.WorkspaceService]: [WorkspaceRoleName.WorkspaceOwner],
    [ResourceType.UserResource]: [
      WorkspaceRoleName.WorkspaceOwner,
      WorkspaceRoleName.WorkspaceResearcher,
    ],
  };

  const historyRolesByResourceType = {
    [ResourceType.Workspace]: [
      RoleName.TREAdmin,
      WorkspaceRoleName.WorkspaceOwner,
    ],
    [ResourceType.SharedService]: [RoleName.TREAdmin],
    [ResourceType.WorkspaceService]: [WorkspaceRoleName.WorkspaceOwner],
    [ResourceType.UserResource]: [
      WorkspaceRoleName.WorkspaceOwner,
      WorkspaceRoleName.WorkspaceResearcher,
    ],
  };

  const operationsRoles =
    operationsRolesByResourceType[props.resource.resourceType];
  const historyRoles = historyRolesByResourceType[props.resource.resourceType];
  const workspaceId = workspaceCtx.workspace?.id || "";

  return (
    <Tabs defaultValue="overview" aria-label="Resource Menu" className="tre-resource-panel">
      <Tabs.List>
        <Tabs.Tab value="overview" data-order={1} data-title="Overview">
          Overview
        </Tabs.Tab>
        {!props.readonly && <Tabs.Tab value="details">Details</Tabs.Tab>}
        {!props.readonly && historyRoles && (
          <Tabs.Tab value="history">History</Tabs.Tab>
        )}
        {!props.readonly && operationsRoles && (
          <Tabs.Tab value="operations">Operations</Tabs.Tab>
        )}
      </Tabs.List>

      <Tabs.Panel value="overview">
        <div style={{ padding: 5 }}>
          {props.readonly}
          <ReactMarkdown remarkPlugins={[remarkGfm]}>
            {props.resource.properties?.overview ||
              props.resource.properties?.description}
          </ReactMarkdown>
        </div>
      </Tabs.Panel>
      {!props.readonly && (
        <Tabs.Panel value="details">
          <ResourcePropertyPanel resource={props.resource} />
          <ResourceDebug resource={props.resource} />
        </Tabs.Panel>
      )}
      {!props.readonly && historyRoles && (
        <Tabs.Panel value="history">
          <SecuredByRole
            allowedAppRoles={historyRoles}
            allowedWorkspaceRoles={historyRoles}
            workspaceId={workspaceId}
            errorString={`Must have ${historyRoles.join(" or ")} role`}
            element={<ResourceHistoryList resource={props.resource} />}
          />
        </Tabs.Panel>
      )}
      {!props.readonly && operationsRoles && (
        <Tabs.Panel value="operations">
          <SecuredByRole
            allowedAppRoles={operationsRoles}
            allowedWorkspaceRoles={operationsRoles}
            workspaceId={workspaceId}
            errorString={`Must have ${operationsRoles.join(" or ")} role`}
            element={<ResourceOperationsList resource={props.resource} />}
          />
        </Tabs.Panel>
      )}
    </Tabs>
  );
};
