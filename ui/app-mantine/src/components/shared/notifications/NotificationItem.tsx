import React, { useEffect, useState } from "react";
import { Anchor, Group, Progress, Skeleton } from "@mantine/core";
import {
  IconAlertCircleFilled,
  IconChevronDown,
  IconChevronUp,
  IconCircleCheck,
  IconClock,
  IconLoader2,
} from "@tabler/icons-react";
import { TRENotification } from "../../../models/treNotification";
import {
  awaitingStates,
  completedStates,
  failedStates,
  inProgressStates,
  Operation,
  OperationStep,
} from "../../../models/operation";
import { Link } from "react-router-dom";
import moment from "moment";
import { useInterval } from "./useInterval";
import { HttpMethod, useAuthApiCall } from "../../../hooks/useAuthApiCall";
import { ApiEndpoint } from "../../../models/apiEndpoints";
import { getResourceFromResult, Resource } from "../../../models/resource";
import { NotificationPoller } from "./NotificationPoller";
import { APIError } from "../../../models/exceptions";
import { ExceptionLayout } from "../ExceptionLayout";
import { addUpdateOperation } from "./operationsSlice";
import { useAppDispatch } from "../../../hooks/customReduxHooks";

interface NotificationItemProps {
  operation: Operation;
  showCallout: (o: Operation, r: Resource) => void;
}

export const NotificationItem: React.FunctionComponent<
  NotificationItemProps
> = (props: NotificationItemProps) => {
  const [now, setNow] = useState(moment.utc());
  const [isExpanded, setIsExpanded] = useState(false);
  const [notification, setNotification] = useState({} as TRENotification);
  const [loadingNotification, setLoadingNotification] = useState(true);
  const [errorNotification, setErrorNotification] = useState(false);
  const dispatch = useAppDispatch();

  const apiCall = useAuthApiCall();
  const [apiError, setApiError] = useState({} as APIError);

  const getRelativeTime = (createdWhen: number) => {
    return moment.utc(moment.unix(createdWhen)).from(now);
  };

  useEffect(() => {
    const setupNotification = async (op: Operation) => {
      // ignore if we've already set this operation up
      if (notification.resource) return;

      let ws = null;
      let resource = null;

      try {
        // is this a workspace, or workspace child resource operation?
        if (op.resourcePath.indexOf(ApiEndpoint.Workspaces) !== -1) {
          const wsId = op.resourcePath.split("/")[2];
          let scopeId = (
            await apiCall(
              `${ApiEndpoint.Workspaces}/${wsId}/scopeid`,
              HttpMethod.Get,
            )
          ).workspaceAuth.scopeId;
          ws = (
            await apiCall(
              `${ApiEndpoint.Workspaces}/${wsId}`,
              HttpMethod.Get,
              scopeId,
            )
          ).workspace;

          // is a workspace child resource operation
          if (op.resourcePath.split("/").length >= 3) {
            let r = await apiCall(op.resourcePath, HttpMethod.Get, scopeId);
            resource = getResourceFromResult(r);
            // is a workspace operation
          } else {
            resource = ws;
          }
        } else {
          let r = await apiCall(op.resourcePath, HttpMethod.Get);
          resource = getResourceFromResult(r);
        }
        setNotification({ operation: op, resource: resource, workspace: ws });
      } catch (err: any) {
        err.userMessage = `Error retrieving operation details for ${props.operation.id}`;
        setApiError(err);
        setErrorNotification(true);
      }
      setLoadingNotification(false);
    };

    setupNotification(props.operation);
  }, [props.operation, apiCall, notification.resource]);

  // update the 'now' time for comparison
  useInterval(() => {
    setNow(moment.utc());
  }, 10000);

  const getIconForStatus = (status: string) => {
    if (failedStates.includes(status))
      return <IconAlertCircleFilled color="red" size={16} />;
    if (completedStates.includes(status))
      return <IconCircleCheck color="green" size={16} />;
    if (awaitingStates.includes(status))
      return <IconClock color="#cccccc" size={16} />;
    return <IconLoader2 color="var(--mantine-color-brand-6)" size={16} />;
  };

  const getProgressValue = (status: string) => {
    if (awaitingStates.includes(status)) return 0;
    if (completedStates.includes(status)) return 100;
    return 100;
  };

  const isIndeterminate = (status: string) =>
    !awaitingStates.includes(status) && !completedStates.includes(status);

  const updateOperation = (operation: Operation) => {
    dispatch(addUpdateOperation(operation));
    if (completedStates.includes(operation.status)) {
      props.showCallout(operation, notification.resource);
    }
  };

  return (
    <>
      {props.operation.dismiss ? (
        <></>
      ) : loadingNotification ? (
        <li>
          <Skeleton height={8} mt={6} width="70%" />
          <Skeleton height={8} mt={6} />
          <Skeleton height={8} mt={6} width="90%" />
        </li>
      ) : errorNotification ? (
        <li>
          <ExceptionLayout e={apiError} />
        </li>
      ) : (
        <li className="tre-notification-item">
          {inProgressStates.indexOf(props.operation.status) !== -1 && (
            <NotificationPoller
              notification={notification}
              updateOperation={(operation: Operation) =>
                updateOperation(operation)
              }
            />
          )}

          <Link
            style={{
              textDecoration: "none",
              fontWeight: "bold",
              color: "var(--mantine-color-brand-6)",
              display: "flex",
              alignItems: "center",
              gap: 8,
            }}
            to={props.operation.resourcePath}
          >
            {getIconForStatus(props.operation.status)}
            {notification.resource.properties.display_name}:{" "}
            {props.operation.action}
          </Link>
          <Progress
            value={getProgressValue(props.operation.status)}
            size={4}
            mt={4}
            striped={isIndeterminate(props.operation.status)}
            animated={isIndeterminate(props.operation.status)}
            color="brand"
          />
          <div style={{ fontSize: 12, marginTop: 4 }}>
            {notification.resource.resourceType} is{" "}
            {props.operation.status}
          </div>

          <Group justify="space-between" style={{ marginTop: "10px" }}>
            <div>
              {props.operation.steps &&
              props.operation.steps.length > 0 &&
              !(
                props.operation.steps.length === 1 &&
                props.operation.steps[0].templateStepId === "main"
              ) ? (
                <Anchor
                  title={isExpanded ? "Show less" : "Show more"}
                  href="#"
                  onClick={(e) => {
                    e.preventDefault();
                    setIsExpanded(!isExpanded);
                  }}
                  style={{ position: "relative", top: "2px" }}
                >
                  {isExpanded ? (
                    <IconChevronUp aria-label="Expand Steps" size={16} />
                  ) : (
                    <IconChevronDown aria-label="Collapse Steps" size={16} />
                  )}
                </Anchor>
              ) : (
                " "
              )}
            </div>
            <div className="tre-notification-time">
              {getRelativeTime(props.operation.createdWhen)}
            </div>
          </Group>

          {isExpanded && (
            <>
              <ul className="tre-notifications-steps-list">
                {props.operation.steps &&
                  props.operation.steps.map((s: OperationStep, i: number) => {
                    return (
                      <li key={i}>
                        <span
                          style={{
                            position: "relative",
                            top: "2px",
                            marginRight: "10px",
                            display: "inline-flex",
                          }}
                        >
                          {getIconForStatus(s.status)}
                        </span>
                        {s.templateStepId === "main" ? (
                          <>
                            {notification.resource.properties.display_name}:{" "}
                            {props.operation.action}
                          </>
                        ) : (
                          s.stepTitle
                        )}
                      </li>
                    );
                  })}
              </ul>
            </>
          )}
        </li>
      )}
    </>
  );
};
