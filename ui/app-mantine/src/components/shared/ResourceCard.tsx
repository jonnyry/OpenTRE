import React, { useCallback, useContext, useState } from "react";
import {
  ComponentAction,
  VMPowerStates,
  Resource,
} from "../../models/resource";
import {
  ActionIcon,
  Box,
  Button,
  Group,
  Popover,
  Skeleton,
  Stack,
  Text,
  Tooltip,
} from "@mantine/core";
import { IconInfoCircle } from "@tabler/icons-react";
import { useNavigate } from "react-router-dom";
import moment from "moment";
import { ResourceContextMenu } from "./ResourceContextMenu";
import { useComponentManager } from "../../hooks/useComponentManager";
import { StatusBadge } from "./StatusBadge";
import { actionsDisabledStates, successStates } from "../../models/operation";
import { PowerStateBadge } from "./PowerStateBadge";
import { ResourceType } from "../../models/resourceType";
import { WorkspaceContext } from "../../contexts/WorkspaceContext";
import { CostsTag } from "./CostsTag";
import { ConfirmCopyUrlToClipboard } from "./ConfirmCopyUrlToClipboard";
import { AppRolesContext } from "../../contexts/AppRolesContext";
import { SecuredByRole } from "./SecuredByRole";
import { RoleName, WorkspaceRoleName } from "../../models/roleNames";
import { UserResource } from "../../models/userResource";
import { CachedUser } from "../../models/user";

interface ResourceCardProps {
  resource: Resource;
  itemId: number;
  selectResource?: (resource: Resource) => void;
  onUpdate: (resource: Resource) => void;
  onDelete: (resource: Resource) => void;
  readonly?: boolean;
  isExposedExternally?: boolean;
  usersCache?: Map<string, CachedUser>; // ownerId -> user info mapping
}

export const ResourceCard: React.FunctionComponent<ResourceCardProps> = (
  props: ResourceCardProps,
) => {
  const [loading] = useState(false);
  const [showCopyUrl, setShowCopyUrl] = useState(false);
  const [showInfo, setShowInfo] = useState(false);
  const workspaceCtx = useContext(WorkspaceContext);
  const latestUpdate = useComponentManager(
    props.resource,
    (r: Resource) => {
      props.onUpdate(r);
    },
    (r: Resource) => {
      props.onDelete(r);
    },
  );
  const navigate = useNavigate();

  // Get owner display name from cache or fallback to ownerId
  const getOwnerDisplayName = useCallback(() => {
    if (props.resource.resourceType === ResourceType.UserResource) {
      const userResource = props.resource as UserResource;
      if (userResource.ownerId && userResource.ownerId.trim()) {
        return props.usersCache?.get(userResource.ownerId)?.displayName || userResource.ownerId;
      }
    }
    return null;
  }, [props.resource, props.usersCache]);

  // Get owner email from cache
  const getOwnerEmail = useCallback(() => {
    if (props.resource.resourceType === ResourceType.UserResource) {
      const userResource = props.resource as UserResource;
      if (userResource.ownerId && userResource.ownerId.trim()) {
        return props.usersCache?.get(userResource.ownerId)?.email;
      }
    }
    return null;
  }, [props.resource, props.usersCache]);

  const costTagRolesByResourceType = {
    [ResourceType.Workspace]: [
      RoleName.TREAdmin,
      WorkspaceRoleName.WorkspaceOwner,
    ],
    [ResourceType.SharedService]: [RoleName.TREAdmin],
    [ResourceType.WorkspaceService]: [WorkspaceRoleName.WorkspaceOwner],
    [ResourceType.UserResource]: [WorkspaceRoleName.WorkspaceOwner], // when implemented WorkspaceRoleName.WorkspaceResearcher]
  };

  const costsTagsRoles =
    costTagRolesByResourceType[props.resource.resourceType];

  const goToResource = useCallback(() => {
    const { resource } = props;
    const { resourceType, resourcePath, id } = resource;

    // shared services are accessed from the root and the workspace, have to handle the URL differently
    const resourceUrl =
      ResourceType.SharedService === resourceType && workspaceCtx.workspace.id
        ? id
        : resourcePath;

    props.selectResource?.(resource);
    navigate(resourceUrl);
  }, [navigate, props, workspaceCtx.workspace]);

  let connectUri =
    props.resource.properties && props.resource.properties.connection_uri;
  const shouldDisable = () => {
    return (
      latestUpdate.componentAction === ComponentAction.Lock ||
      actionsDisabledStates.includes(props.resource.deploymentStatus) ||
      !props.resource.isEnabled ||
      (props.resource.azureStatus?.powerState &&
        props.resource.azureStatus.powerState !== VMPowerStates.Running)
    );
  };

  const resourceStatus = latestUpdate.operation?.status
    ? latestUpdate.operation.status
    : props.resource.deploymentStatus;

  // Decide what to show as the top-right header badge
  let headerBadge = <></>;
  if (
    latestUpdate.componentAction !== ComponentAction.Lock &&
    props.resource.azureStatus?.powerState &&
    successStates.includes(resourceStatus) &&
    props.resource.isEnabled
  ) {
    headerBadge = (
      <PowerStateBadge state={props.resource.azureStatus.powerState} />
    );
  } else {
    headerBadge = (
      <StatusBadge resource={props.resource} status={resourceStatus} />
    );
  }

  const appRoles = useContext(AppRolesContext);
  const authNotProvisioned =
    props.resource.resourceType === ResourceType.Workspace &&
    !props.resource.properties.scope_id;
  const enableClickOnCard =
    !authNotProvisioned || appRoles.roles.includes(RoleName.TREAdmin);
  const workspaceId =
    props.resource.resourceType === ResourceType.Workspace
      ? props.resource.id
      : "";

  return (
    <>
      {loading ? (
        <Box style={baseCardStyles}>
          <Box style={headerStyles}>
            <Skeleton height={20} width="70%" />
          </Box>
          <Box style={bodyStyles}>
            <Skeleton height={14} mt={8} />
            <Skeleton height={14} mt={8} />
          </Box>
          <Box style={footerStyles}>
            <Skeleton height={14} />
          </Box>
        </Box>
      ) : (
        <Tooltip
          label="Authentication has not yet been provisioned for this resource."
          disabled={!authNotProvisioned}
        >
          <Box
            id={`card-${props.resource.id}`}
            style={{
              ...baseCardStyles,
              ...(enableClickOnCard ? clickableCardStyles : {}),
            }}
            onClick={() => {
              if (enableClickOnCard) goToResource();
            }}
          >
            <Group wrap="nowrap" align="flex-start">
              <Box style={{ ...headerStyles, flex: 1 }}>
                {props.resource.properties.display_name}
              </Box>
              {headerBadge}
            </Group>
            {props.resource.resourceType === ResourceType.UserResource && getOwnerDisplayName() && (
              <Box style={userResourceOwner}>
                <Text size="sm" c="dimmed" mt={5}>
                  {getOwnerDisplayName()}
                </Text>
              </Box>
            )}
            <Box style={bodyStyles}>
              <Text>{props.resource.properties.description}</Text>
            </Box>

            <Group wrap="nowrap" style={footerStyles}>
              <Group style={{ flex: 1 }}>
                <Popover
                  opened={showInfo}
                  onChange={setShowInfo}
                  width={320}
                  withArrow
                  position="bottom-start"
                >
                  <Popover.Target>
                    <ActionIcon
                      variant="subtle"
                      id={`item-${props.itemId}`}
                      onClick={(e) => {
                        // Stop onClick triggering parent handler
                        e.stopPropagation();
                        setShowInfo(!showInfo);
                      }}
                    >
                      <IconInfoCircle size={18} />
                    </ActionIcon>
                  </Popover.Target>
                  <Popover.Dropdown onClick={(e) => e.stopPropagation()}>
                    <Text fw={600} size="lg" mb={12}>
                      {props.resource.templateName} (
                      {props.resource.templateVersion})
                    </Text>
                    <Stack gap={5}>
                      <Group gap={5}>
                        <Box style={calloutKeyStyles}>Resource Id:</Box>
                        <Box style={calloutValueStyles}>
                          {props.resource.id}
                        </Box>
                      </Group>
                      <Group gap={5}>
                        <Box style={calloutKeyStyles}>Last Modified By:</Box>
                        <Box style={calloutValueStyles}>
                          {props.resource.user.name}
                        </Box>
                      </Group>
                      {props.resource.resourceType ===
                        ResourceType.UserResource &&
                        (props.resource as UserResource).ownerId &&
                        (props.resource as UserResource).ownerId.trim() && (
                          <>
                            <Group gap={5}>
                              <Box style={calloutKeyStyles}>Owner ID:</Box>
                              <Box style={calloutValueStyles}>
                                {(props.resource as UserResource).ownerId}
                              </Box>
                            </Group>
                            {getOwnerDisplayName() && (
                              <Group gap={5}>
                                <Box style={calloutKeyStyles}>Owner:</Box>
                                <Box style={calloutValueStyles}>
                                  {getOwnerDisplayName()}
                                  {getOwnerEmail() && (
                                    <>
                                      {" "}
                                      <a
                                        href={`mailto:${getOwnerEmail()}`}
                                        style={{ textDecoration: "none" }}
                                      >
                                        ({getOwnerEmail()})
                                      </a>
                                    </>
                                  )}
                                </Box>
                              </Group>
                            )}
                          </>
                        )}
                      <Group gap={5}>
                        <Box style={calloutKeyStyles}>Last Updated:</Box>
                        <Box style={calloutValueStyles}>
                          {moment
                            .unix(props.resource.updatedWhen)
                            .toDate()
                            .toDateString()}
                        </Box>
                      </Group>
                    </Stack>
                  </Popover.Dropdown>
                </Popover>
                {!props.readonly && (
                  <ResourceContextMenu
                    resource={props.resource}
                    componentAction={latestUpdate.componentAction}
                  />
                )}
              </Group>
              <SecuredByRole
                allowedAppRoles={costsTagsRoles}
                allowedWorkspaceRoles={costsTagsRoles}
                workspaceId={workspaceId}
                element={<CostsTag resourceId={props.resource.id} resourceType={props.resource.resourceType} />}
              />
              {connectUri && (
                <Button
                  onClick={(e) => {
                    e.stopPropagation();
                    props.isExposedExternally === false
                      ? setShowCopyUrl(true)
                      : window.open(connectUri);
                  }}
                  disabled={shouldDisable()}
                  title={
                    shouldDisable()
                      ? "Resource must be enabled, successfully deployed & powered on to connect"
                      : "Connect to resource"
                  }
                  w={130}
                  m={10}
                >
                  Connect
                </Button>
              )}
              {showCopyUrl && (
                <ConfirmCopyUrlToClipboard
                  onDismiss={() => setShowCopyUrl(false)}
                  resource={props.resource}
                />
              )}
            </Group>
          </Box>
        </Tooltip>
      )}
    </>
  );
};

const baseCardStyles: React.CSSProperties = {
  width: "100%",
  borderRadius: "5px",
  boxShadow: "0 1.6px 3.6px 0 rgba(0,0,0,.132),0 .3px .9px 0 rgba(0,0,0,.108)",
  backgroundColor: "#fff",
  padding: 10,
};

const clickableCardStyles: React.CSSProperties = {
  cursor: "pointer",
  transition: "all .2s ease-in-out",
};

const headerStyles: React.CSSProperties = {
  padding: "5px 10px",
  fontSize: "1.2rem",
};

const bodyStyles: React.CSSProperties = {
  padding: "10px 10px",
  minHeight: "40px",
};

const userResourceOwner: React.CSSProperties = {
  padding: "0px 10px",
  minHeight: "40px",
};

const footerStyles: React.CSSProperties = {
  minHeight: "30px",
  alignItems: "center",
};

const calloutKeyStyles: React.CSSProperties = {
  width: 160,
};

const calloutValueStyles: React.CSSProperties = {
  maxWidth: 400,
};
