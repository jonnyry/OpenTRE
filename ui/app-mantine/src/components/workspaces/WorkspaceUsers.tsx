import * as React from "react";
import { useState, useCallback, useEffect, useMemo, useContext } from "react";
import { HttpMethod, useAuthApiCall } from "../../hooks/useAuthApiCall";
import { APIError } from "../../models/exceptions";
import { WorkspaceContext } from "../../contexts/WorkspaceContext";
import { ApiEndpoint } from "../../models/apiEndpoints";
import { LoadingState } from "../../models/loadingState";
import { ExceptionLayout } from "../shared/ExceptionLayout";
import { AppRolesContext } from "../../contexts/AppRolesContext";

import {
  Avatar,
  Button,
  Group,
  Loader,
  Modal,
  Stack,
  Table,
  Text,
  Title,
} from "@mantine/core";
import { IconPlus, IconTrash } from "@tabler/icons-react";
import { useNavigate, Route, Routes } from "react-router-dom";
import { destructiveButtonColor } from "../../styles";
import { WorkSpaceUsersAssignNew } from "./WorkspaceUsersAssignNew";
import config from "../../config.json";

interface IUser {
  id: string;
  user_id: string;
  key: string;
  displayName: string;
  userPrincipalName: string;
  role: IUserRole;
  roles: IUserRole[];
}

interface IUserRole {
  id: string;
  displayName: string;
  type: string;
}

export const WorkspaceUsers: React.FunctionComponent = () => {
  const [state, setState] = useState({
    users: [] as IUser[],
    apiError: undefined as APIError | undefined,
    loadingState: LoadingState.Loading,
  });

  const [selectedUserRole, setSelectedUserRole] = useState<IUser | undefined>(undefined);
  const [hideCancelDialog, setHideCancelDialog] = useState(true);
  const [deassigning, setDeassigning] = useState(false);
  const [deassignmentError, setDeassignmentError] = useState(false);
  const [apiError, setApiError] = useState({} as APIError);

  const appRolesCtx = useContext(AppRolesContext);
  const [isTreAdmin, setIsTreAdmin] = useState(false);

  useEffect(() => {
    setIsTreAdmin(appRolesCtx.roles.includes("TREAdmin"));
  }, [appRolesCtx.roles]);

  const navigate = useNavigate();
  const apiCall = useAuthApiCall();
  const { workspace, roles, workspaceApplicationIdURI } = useContext(WorkspaceContext);

  const [loadingUsers, setloadingUsers] = useState(false);

  const userManagementWorkspaceMinVersion = "2.2.0";

  const isTemplateVersionValid = (): Boolean => {
    const templateVersion = workspace.templateVersion;
    const templateElements = templateVersion.split(".");
    const major = parseInt(templateElements[0]);
    const minor = parseInt(templateElements[1]);

    const expectedVersion = userManagementWorkspaceMinVersion.split(".");
    const expectedMajor = parseInt(expectedVersion[0]);
    const expectedMinor = parseInt(expectedVersion[1]);

    // Base template version 2.2.0 is the minimum required
    return (major > expectedMajor || (major === expectedMajor && minor >= expectedMinor));
  }

  const allowUserManagement = useMemo(() => {
    return isTreAdmin
      && isTemplateVersionValid()
      && config.userManagementEnabled
      && (workspace.properties["create_aad_groups"] === "true" || workspace.properties["create_aad_groups"] === true);
  }, [isTreAdmin, workspace, isTemplateVersionValid]);

  const getUsers = useCallback(async () => {
    setState((prevState) => ({
      ...prevState,
      apiError: undefined,
      loadingState: LoadingState.Loading,
    }));

    setloadingUsers(true);
    try {
      const scopeId = roles.length > 0 ? workspaceApplicationIdURI : "";
      const result = await apiCall(
        `${ApiEndpoint.Workspaces}/${workspace.id}/${ApiEndpoint.Users}`,
        HttpMethod.Get,
        scopeId,
      );

      const users = result.users
        .flatMap((user: any) =>
          user.roles.map((role: any) => ({
            id: `${user.id}__${role.id}`,
            user_id: user.id,
            displayName: user.displayName,
            userPrincipalName: user.userPrincipalName,
            role: role,
            roles: user.roles,
          })),
        )
        .sort((a: { role: any }, b: { role: any }) =>
          a.role.id.localeCompare(b.role.id),
        );

      setState({ users, apiError: undefined, loadingState: LoadingState.Ok });
    } catch (err: any) {
      err.userMessage = "Error retrieving users";
      setState({ users: [], apiError: err, loadingState: LoadingState.Error });
    }
    setloadingUsers(false);
  }, [apiCall, workspace.id, roles.length, workspaceApplicationIdURI]);

  const addedAssignment = async () => {
    navigate(-1);
    await getUsers();
  }

  useEffect(() => {
    getUsers();
  }, [getUsers]);

  // De-assign user from role
  const deassignUser = useCallback(async () => {
    try {
      setDeassigning(true);

      await apiCall(`${ApiEndpoint.Workspaces}/${workspace.id}/${ApiEndpoint.Users}/assign?user_id=${selectedUserRole?.user_id}&role_id=${selectedUserRole?.role.id}`,
        HttpMethod.Delete, "");

      await getUsers();


      setSelectedUserRole(undefined);
      setHideCancelDialog(true);
      setDeassigning(false);

    } catch (err: any) {
      err.userMessage = "Error deassigning user";
      setApiError(err);
      setDeassignmentError(true);
      setDeassigning(false);
    }
  }, [apiCall, selectedUserRole, workspace.id, getUsers]);

  // group users by role, preserving the sorted order already applied in getUsers
  const groupedUsers = useMemo(() => {
    const groups: Array<{ roleId: string; roleName: string; users: IUser[] }> = [];
    const groupIndex: Record<string, number> = {};

    state.users.forEach((user) => {
      if (groupIndex[user.role.id] === undefined) {
        groupIndex[user.role.id] = groups.length;
        groups.push({ roleId: user.role.id, roleName: user.role.displayName, users: [] });
      }
      groups[groupIndex[user.role.id]].users.push(user);
    });

    return groups;
  }, [state.users]);

  const initials = (name: string) =>
    name
      .split(" ")
      .map((n) => n[0])
      .slice(0, 2)
      .join("");

  return (
    <>
      <Group justify="space-between" className="tre-panel">
        <Title order={1} mb={0} mr={30}>
          Users
        </Title>
        {allowUserManagement && (
          <Group>
            <Button
              variant="subtle"
              leftSection={<IconPlus size={16} />}
              onClick={() => navigate("new")}
            >
              Assign New
            </Button>
            {selectedUserRole && (
              <Button
                variant="subtle"
                color="red"
                leftSection={<IconTrash size={16} />}
                onClick={() => setHideCancelDialog(false)}
              >
                De-assign
              </Button>
            )}
          </Group>
        )}
      </Group>
      {state.apiError && <ExceptionLayout e={state.apiError} />}
      <div className="tre-resource-panel" style={{ padding: "0px" }}>
        {!loadingUsers &&
          groupedUsers.map((group) => (
            <div key={group.roleId}>
              <Text fw={600} p="sm" bg="gray.0">
                {group.roleName} ({group.users.length})
              </Text>
              <Table verticalSpacing="sm" highlightOnHover>
                <Table.Tbody>
                  {group.users.map((user) => (
                    <Table.Tr
                      key={user.id}
                      onClick={() =>
                        allowUserManagement &&
                        setSelectedUserRole(
                          selectedUserRole?.id === user.id ? undefined : user,
                        )
                      }
                      bg={
                        selectedUserRole?.id === user.id
                          ? "brand.0"
                          : undefined
                      }
                      style={{
                        cursor: allowUserManagement ? "pointer" : "default",
                      }}
                    >
                      <Table.Td>
                        <Group gap="sm">
                          <Avatar radius="xl">
                            {initials(user.displayName)}
                          </Avatar>
                          <div>
                            <Text size="sm">{user.displayName}</Text>
                            <Text size="xs" c="dimmed">
                              {user.userPrincipalName}
                            </Text>
                          </div>
                        </Group>
                      </Table.Td>
                    </Table.Tr>
                  ))}
                </Table.Tbody>
              </Table>
            </div>
          ))}
      </div>
      {loadingUsers && (
        <Stack p="md">
          <Loader />
        </Stack>
      )}
      <Modal
        opened={!hideCancelDialog}
        onClose={() => setHideCancelDialog(true)}
        title="De-assign Role?"
      >
        <Text>
          Are you sure you want to remove {selectedUserRole?.displayName} from
          the {selectedUserRole?.role.displayName} Role?
        </Text>
        {deassignmentError && <ExceptionLayout e={apiError} />}
        {deassigning ? (
          <Group justify="center" mt="md">
            <Loader size="lg" />
            <Text>Submitting...</Text>
          </Group>
        ) : (
          <Group justify="flex-end" mt="md">
            <Button onClick={() => setHideCancelDialog(true)} variant="default">
              Back
            </Button>
            <Button onClick={deassignUser} color={destructiveButtonColor}>
              De-assign User
            </Button>
          </Group>
        )}
      </Modal>

      <Routes>
        <Route path="new" element={
          <WorkSpaceUsersAssignNew onAssignUser={addedAssignment} />
        } />
      </Routes>
    </>
  );
};
