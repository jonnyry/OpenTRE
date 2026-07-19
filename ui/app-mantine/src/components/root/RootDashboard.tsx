import React, { useContext } from "react";
import { Workspace } from "../../models/workspace";

import { WorkspaceList } from "../workspaces/WorkspaceList";
import { Resource } from "../../models/resource";
import { Box, Button, Group } from "@mantine/core";
import { IconPlus } from "@tabler/icons-react";
import { ResourceType } from "../../models/resourceType";
import { CreateUpdateResourceContext } from "../../contexts/CreateUpdateResourceContext";
import { RoleName } from "../../models/roleNames";
import { SecuredByRole } from "../shared/SecuredByRole";

interface RootDashboardProps {
  selectWorkspace?: (workspace: Workspace) => void;
  workspaces: Array<Workspace>;
  updateWorkspace: (w: Workspace) => void;
  removeWorkspace: (w: Workspace) => void;
  addWorkspace: (w: Workspace) => void;
}

export const RootDashboard: React.FunctionComponent<RootDashboardProps> = (
  props: RootDashboardProps,
) => {
  const createFormCtx = useContext(CreateUpdateResourceContext);

  return (
    <>
      <Box className="tre-panel">
        <Group justify="space-between">
          <h1>Workspaces</h1>
          <SecuredByRole
            allowedAppRoles={[RoleName.TREAdmin]}
            element={
              <Button
                leftSection={<IconPlus size={16} />}
                onClick={() => {
                  createFormCtx.openCreateForm({
                    resourceType: ResourceType.Workspace,
                    onAdd: (r: Resource) => props.addWorkspace(r as Workspace),
                  });
                }}
              >
                Create new
              </Button>
            }
          />
        </Group>
        <WorkspaceList
          workspaces={props.workspaces}
          updateWorkspace={props.updateWorkspace}
          removeWorkspace={props.removeWorkspace}
          addWorkspace={props.addWorkspace}
        />
      </Box>
    </>
  );
};
