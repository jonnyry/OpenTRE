import React from "react";
import { Box, Group, Progress, Stack, Text } from "@mantine/core";
import { ResourceContextMenu } from "../shared/ResourceContextMenu";
import {
  ComponentAction,
  Resource,
  ResourceUpdate,
} from "../../models/resource";
import { StatusBadge } from "./StatusBadge";
import { PowerStateBadge } from "./PowerStateBadge";

interface ResourceHeaderProps {
  resource: Resource;
  latestUpdate: ResourceUpdate;
  readonly?: boolean;
}

export const ResourceHeader: React.FunctionComponent<ResourceHeaderProps> = (
  props: ResourceHeaderProps,
) => {
  return (
    <>
      {props.resource && props.resource.id && (
        <div className="tre-panel">
          <Stack gap={0}>
            <Box
              style={!props.readonly ? { borderBottom: "1px #999 solid" } : {}}
            >
              <Group wrap="nowrap" align="flex-start">
                <Box style={{ flexGrow: 1 }}>
                  <div style={{ display: "flex", alignItems: "center" }}>
                    <h1
                      style={{
                        marginLeft: 5,
                        marginTop: 5,
                        marginRight: 15,
                        marginBottom: 10,
                      }}
                    >
                      {props.resource.properties?.display_name}
                    </h1>
                    {props.resource.azureStatus?.powerState && (
                      <PowerStateBadge
                        state={props.resource.azureStatus.powerState}
                      />
                    )}
                  </div>
                </Box>
                {(props.latestUpdate.operation ||
                  props.resource.deploymentStatus) && (
                  <Box style={{ alignSelf: "center" }}>
                    <StatusBadge
                      resource={props.resource}
                      status={
                        props.latestUpdate.operation?.status
                          ? props.latestUpdate.operation.status
                          : props.resource.deploymentStatus
                      }
                    />
                  </Box>
                )}
              </Group>
            </Box>
            {!props.readonly && (
              <Box>
                <ResourceContextMenu
                  resource={props.resource}
                  commandBar={true}
                  componentAction={props.latestUpdate.componentAction}
                />
              </Box>
            )}

            {props.latestUpdate.componentAction === ComponentAction.Lock && (
              <Box>
                <Text size="sm" c="dimmed" mb={4}>
                  Resource locked while it updates
                </Text>
                <Progress value={100} size={2} striped animated color="brand" />
              </Box>
            )}
          </Stack>
        </div>
      )}
    </>
  );
};
