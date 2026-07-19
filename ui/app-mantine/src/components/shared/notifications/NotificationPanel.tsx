import {
  ActionIcon,
  Alert,
  Anchor,
  Drawer,
  Popover,
  Progress,
  Text,
} from "@mantine/core";
import { IconBell, IconCheck, IconX } from "@tabler/icons-react";
import React, { useEffect, useState } from "react";
import {
  completedStates,
  inProgressStates,
  Operation,
  successStates,
} from "../../../models/operation";
import { NotificationItem } from "./NotificationItem";
import { HttpMethod, useAuthApiCall } from "../../../hooks/useAuthApiCall";
import { ApiEndpoint } from "../../../models/apiEndpoints";
import { Resource } from "../../../models/resource";
import {
  useAppDispatch,
  useAppSelector,
} from "../../../hooks/customReduxHooks";
import {
  setInitialOperations,
  dismissCompleted,
} from "../../shared/notifications/operationsSlice";

export const NotificationPanel: React.FunctionComponent = () => {
  const [isOpen, setIsOpen] = useState(false);
  const [showCallout, setShowCallout] = useState(false);
  const [calloutDetails, setCalloutDetails] = useState({
    title: "",
    text: "",
    success: true,
  });
  const apiCall = useAuthApiCall();
  const operations = useAppSelector((state) => state.operations);
  const dispatch = useAppDispatch();

  useEffect(() => {
    const loadAllOps = async () => {
      let opsToAdd = (
        await apiCall(`${ApiEndpoint.Operations}`, HttpMethod.Get)
      ).operations as Array<Operation>;
      dispatch(setInitialOperations(opsToAdd));
    };

    loadAllOps();
  }, [apiCall, dispatch]);

  const callout = (o: Operation, r: Resource) => {
    if (successStates.includes(o.status)) {
      setCalloutDetails({
        title: "Operation Succeeded",
        text: `${o.action} for ${r.properties.display_name} completed successfully`,
        success: true,
      });
    } else {
      setCalloutDetails({
        title: "Operation Failed",
        text: `${o.action} for ${r.properties.display_name} completed with status ${o.status}`,
        success: false,
      });
    }

    setShowCallout(true);
  };

  const inProgressCount = operations.items.filter((o: Operation) =>
    inProgressStates.includes(o.status),
  ).length;

  const dismissableCount = operations.items.filter(
    (o: Operation) => o.dismiss !== true && completedStates.includes(o.status),
  ).length;

  return (
    <>
      <Popover
        opened={showCallout && !isOpen}
        onChange={setShowCallout}
        position="bottom-end"
        withArrow
        width={320}
      >
        <Popover.Target>
          <ActionIcon
            id="tre-notification-btn"
            className="tre-notifications-button"
            variant="subtle"
            color="white"
            onClick={() => setIsOpen(true)}
            title="Notifications"
            aria-label="Notifications"
          >
            <IconBell size={20} />
          </ActionIcon>
        </Popover.Target>
        <Popover.Dropdown>
          <Text
            fw={600}
            size="lg"
            style={{ display: "flex", alignItems: "center", gap: 8 }}
          >
            {calloutDetails.success ? (
              <IconCheck color="#009900" size={18} />
            ) : (
              <IconX color="#990000" size={18} />
            )}
            {calloutDetails.title}
          </Text>
          <Text size="sm" mt={4}>
            {calloutDetails.text}
          </Text>
        </Popover.Dropdown>
      </Popover>

      {inProgressCount > 0 && (
        <Progress
          value={100}
          size={2}
          striped
          animated
          color="brand"
          style={{ marginTop: -15 }}
        />
      )}

      <Drawer
        opened={isOpen}
        onClose={() => setIsOpen(false)}
        title="Notifications"
        position="right"
      >
        <div className="tre-notifications-dismiss">
          <Anchor
            href="#"
            onClick={(e) => {
              e.preventDefault();
              dispatch(dismissCompleted());
            }}
            c={dismissableCount === 0 ? "dimmed" : undefined}
            style={
              dismissableCount === 0
                ? { pointerEvents: "none" }
                : undefined
            }
          >
            Dismiss Completed
          </Anchor>
        </div>
        {operations.items.length === 0 && (
          <Alert color="teal" mt="md">
            No notifications to display
          </Alert>
        )}
        <ul className="tre-notifications-list">
          {operations.items.map((o: Operation, i: number) => {
            return (
              <NotificationItem
                operation={o}
                key={i}
                showCallout={(o: Operation, r: Resource) => callout(o, r)}
              />
            );
          })}
        </ul>
      </Drawer>
    </>
  );
};
