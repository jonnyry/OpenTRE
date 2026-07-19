import * as React from "react";
import {
  Button,
  Drawer,
  Group,
  Loader,
  MultiSelect,
  Select,
  Stack,
  Text,
} from "@mantine/core";
import { useCallback, useContext, useEffect, useState } from "react";
import { useNavigate } from "react-router-dom";
import { WorkspaceContext } from "../../contexts/WorkspaceContext";
import { HttpMethod, useAuthApiCall } from "../../hooks/useAuthApiCall";
import { ApiEndpoint } from "../../models/apiEndpoints";
import { APIError } from "../../models/exceptions";
import { ExceptionLayout } from "../shared/ExceptionLayout";

interface WorkspaceUsersAssignProps {
  onAssignUser: (request: any) => void;
}

interface AssignableUser {
  displayName: string;
  userPrincipalName: string;
  id: string;
}

interface WorkspaceRole {
  id: string;
  displayName: string;
}

export const WorkSpaceUsersAssignNew: React.FunctionComponent<
  WorkspaceUsersAssignProps
> = (props: WorkspaceUsersAssignProps) => {
  const workspaceCtx = useContext(WorkspaceContext);
  const { workspace } = workspaceCtx;

  const navigate = useNavigate();
  const apiCall = useAuthApiCall();

  const [roleOptions, setRoleOptions] = useState<
    { value: string; label: string }[]
  >([]);
  const [selectedUsers, setSelectedUsers] = useState<string[] | null>(null);
  const [selectedRole, setSelectedRole] = useState<string | null>(null);
  const [assigning, setAssigning] = useState(false);
  const [hasAssignmentError, setHasAssignmentError] = useState(false);
  const [assignmentError, setAssignmentError] = useState({} as APIError);

  // options accumulated across searches, keyed by user id, so previously
  // selected users keep showing a friendly label even after the search text
  // that found them has changed
  const [userOptionsById, setUserOptionsById] = useState<
    Record<string, string>
  >({});
  const [userSearchValue, setUserSearchValue] = useState("");
  const [searchingUsers, setSearchingUsers] = useState(false);

  const dismissPanel = useCallback(() => navigate("../"), [navigate]);

  useEffect(() => {
    if (!userSearchValue) return;

    const handle = setTimeout(async () => {
      try {
        setSearchingUsers(true);
        const scopeId = "";
        const response = await apiCall(
          `${ApiEndpoint.Workspaces}/${workspace.id}/${ApiEndpoint.AssignableUsers}?filter=${userSearchValue}`,
          HttpMethod.Get,
          scopeId,
        );
        const assignableUsers: AssignableUser[] = response.assignable_users;
        setUserOptionsById((prev) => {
          const next = { ...prev };
          assignableUsers.forEach((u) => {
            next[u.id] = `${u.displayName} (${u.userPrincipalName})`;
          });
          return next;
        });
      } catch (err: any) {
        err.userMessage = "Error retrieving assignable users";
      } finally {
        setSearchingUsers(false);
      }
    }, 300);

    return () => clearTimeout(handle);
  }, [userSearchValue, apiCall, workspace.id]);

  const getWorkspaceRoles = useCallback(async () => {
    try {
      const scopeId = "";
      const response = await apiCall(
        `${ApiEndpoint.Workspaces}/${workspace.id}/${ApiEndpoint.Roles}`,
        HttpMethod.Get,
        scopeId,
      );

      const options = response.roles.map((workspaceRole: WorkspaceRole) => ({
        value: workspaceRole.id,
        label: workspaceRole.displayName,
      }));

      setRoleOptions(options);
    } catch (err: any) {
      err.userMessage = "Error retrieving assignable users";
    }
  }, [apiCall, workspace.id]);

  useEffect(() => {
    getWorkspaceRoles();
  }, [getWorkspaceRoles]);

  const assign = useCallback(async () => {
    setAssigning(true);

    const scopeId = "";
    try {
      const response = await apiCall(
        `${ApiEndpoint.Workspaces}/${workspace.id}/${ApiEndpoint.Users}/assign`,
        HttpMethod.Post,
        scopeId,
        {
          role_id: selectedRole,
          user_ids: selectedUsers,
        },
      );
      props.onAssignUser(response);
    } catch (err: any) {
      err.userMessage = "Error assigning workspace user";
      setHasAssignmentError(true);
      setAssignmentError(err);
    }
    setAssigning(false);
  }, [selectedUsers, apiCall, workspace.id, selectedRole, props]);

  const userOptions = Object.entries(userOptionsById).map(
    ([value, label]) => ({ value, label }),
  );

  return (
    <Drawer
      opened={true}
      onClose={dismissPanel}
      title="Assign users to a role"
      position="right"
      size="md"
      closeButtonProps={{ "aria-label": "Close" }}
    >
      <Stack gap="lg" pt="md">
        <Stack gap="xs">
          <Text fw={500} size="sm">
            User
          </Text>
          <MultiSelect
            placeholder="Search users"
            data={userOptions}
            value={selectedUsers || []}
            searchable
            searchValue={userSearchValue}
            onSearchChange={setUserSearchValue}
            onChange={(values) =>
              setSelectedUsers(values.length > 0 ? values : null)
            }
            disabled={assigning}
            rightSection={searchingUsers ? <Loader size="xs" /> : undefined}
            nothingFoundMessage={
              userSearchValue ? "No results found" : undefined
            }
            required
          />
        </Stack>
        <Stack gap="xs">
          <Text fw={500} size="sm">
            Role
          </Text>
          <Select
            placeholder="Select a role"
            data={roleOptions}
            disabled={assigning}
            value={selectedRole}
            onChange={(value) => setSelectedRole(value)}
          />
        </Stack>
        {assigning && (
          <Group>
            <Loader size="sm" />
          </Group>
        )}
        {hasAssignmentError && <ExceptionLayout e={assignmentError} />}
        <Group justify="flex-end">
          <Button
            onClick={() => assign()}
            disabled={assigning || !selectedUsers || !selectedRole}
          >
            Assign
          </Button>
        </Group>
      </Stack>
    </Drawer>
  );
};
