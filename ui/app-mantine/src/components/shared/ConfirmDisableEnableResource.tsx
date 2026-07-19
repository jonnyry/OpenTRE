import { Button, Group, Loader, Modal, Text } from "@mantine/core";
import React, { useContext, useState } from "react";
import { Resource } from "../../models/resource";
import {
  HttpMethod,
  ResultType,
  useAuthApiCall,
} from "../../hooks/useAuthApiCall";
import { WorkspaceContext } from "../../contexts/WorkspaceContext";
import { ResourceType } from "../../models/resourceType";
import { LoadingState } from "../../models/loadingState";
import { APIError } from "../../models/exceptions";
import { ExceptionLayout } from "./ExceptionLayout";
import { useAppDispatch } from "../../hooks/customReduxHooks";
import { addUpdateOperation } from "../shared/notifications/operationsSlice";
import { successButtonColor, destructiveButtonColor } from "../../styles";

interface ConfirmDisableEnableResourceProps {
  resource: Resource;
  isEnabled: boolean;
  onDismiss: () => void;
}

// show a 'are you sure' modal, and then send a patch if the user confirms
export const ConfirmDisableEnableResource: React.FunctionComponent<
  ConfirmDisableEnableResourceProps
> = (props: ConfirmDisableEnableResourceProps) => {
  const apiCall = useAuthApiCall();
  const [loading, setLoading] = useState(LoadingState.Ok);
  const [apiError, setApiError] = useState({} as APIError);
  const workspaceCtx = useContext(WorkspaceContext);
  const dispatch = useAppDispatch();

  const wsAuth =
    props.resource.resourceType === ResourceType.WorkspaceService ||
    props.resource.resourceType === ResourceType.UserResource;

  const toggleDisableCall = async () => {
    setLoading(LoadingState.Loading);
    try {
      let body = { isEnabled: props.isEnabled };
      let op = await apiCall(
        props.resource.resourcePath,
        HttpMethod.Patch,
        wsAuth ? workspaceCtx.workspaceApplicationIdURI : undefined,
        body,
        ResultType.JSON,
        undefined,
        undefined,
        props.resource._etag,
      );
      dispatch(addUpdateOperation(op.operation));
      props.onDismiss();
    } catch (err: any) {
      err.userMessage = "Failed to enable/disable resource";
      setApiError(err);
      setLoading(LoadingState.Error);
    }
  };

  return (
    <Modal
      opened={true}
      onClose={() => props.onDismiss()}
      title={props.isEnabled ? "Enable Resource?" : "Disable Resource?"}
      size={450}
    >
      <Text>
        Are you sure you want to {props.isEnabled ? "enable" : "disable"}{" "}
        {props.resource.properties.display_name}?
      </Text>
      {loading === LoadingState.Ok && (
        <Group justify="flex-end" mt="md">
          <Button onClick={() => props.onDismiss()} variant="default">
            Cancel
          </Button>
          <Button
            onClick={() => toggleDisableCall()}
            color={
              props.isEnabled ? successButtonColor : destructiveButtonColor
            }
          >
            {props.isEnabled ? "Enable" : "Disable"}
          </Button>
        </Group>
      )}
      {loading === LoadingState.Loading && (
        <Group mt="md">
          <Loader size="sm" />
          <Text>Sending request...</Text>
        </Group>
      )}
      {loading === LoadingState.Error && <ExceptionLayout e={apiError} />}
    </Modal>
  );
};
