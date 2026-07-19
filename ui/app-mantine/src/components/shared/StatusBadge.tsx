import { Loader, Text, Tooltip } from "@mantine/core";
import { IconAlertCircleFilled, IconCircleMinus } from "@tabler/icons-react";
import React from "react";
import {
  awaitingStates,
  failedStates,
  inProgressStates,
} from "../../models/operation";
import { Resource } from "../../models/resource";

interface StatusBadgeProps {
  status: string;
  resource?: Resource;
}

export const StatusBadge: React.FunctionComponent<StatusBadgeProps> = (
  props: StatusBadgeProps,
) => {
  let badgeType;
  if (props.status && inProgressStates.indexOf(props.status) !== -1) {
    badgeType = "inProgress";
  } else if (props.status && failedStates.indexOf(props.status) !== -1) {
    badgeType = "failed";
  } else if (props.resource && !props.resource.isEnabled) {
    badgeType = "disabled";
  }

  switch (badgeType) {
    case "inProgress":
      let label = awaitingStates.includes(props.status)
        ? "pending"
        : props.status.replace("_", " ");
      return (
        <div style={{ display: "flex", alignItems: "center", gap: 8, padding: 8 }}>
          <Loader size="xs" />
          <Text size="sm">{label}</Text>
        </div>
      );
    case "failed":
      return (
        <Tooltip
          label="There was an issue with the latest deployment or update for this resource. Please see the Operations panel within the resource for details."
          multiline
          w={260}
        >
          <IconAlertCircleFilled
            aria-label="Error"
            color="red"
            size={18}
            style={{ margin: 8 }}
          />
        </Tooltip>
      );
    case "disabled":
      return (
        <Tooltip label="This resource is disabled">
          <IconCircleMinus
            aria-label="Disabled"
            color="gray"
            size={18}
            style={{ margin: 8 }}
          />
        </Tooltip>
      );
    default:
      return <></>;
  }
};
