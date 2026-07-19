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
import { APIError } from "../../models/exceptions";
import { LoadingState } from "../../models/loadingState";
import { ExceptionLayout } from "./ExceptionLayout";
import { useAppDispatch } from "../../hooks/customReduxHooks";
import { addUpdateOperation } from "../shared/notifications/operationsSlice";
import { destructiveButtonColor } from "../../styles";

interface ConfirmDeleteProps {
  resource: Resource;
  onDismiss: () => void;
}

// show a 'are you sure' modal, and then send a patch if the user confirms
export const ConfirmDeleteResource: React.FunctionComponent<
  ConfirmDeleteProps
> = (props: ConfirmDeleteProps) => {
  const apiCall = useAuthApiCall();
  const [apiError, setApiError] = useState({} as APIError);
  const [loading, setLoading] = useState(LoadingState.Ok);
  const workspaceCtx = useContext(WorkspaceContext);
  const dispatch = useAppDispatch();

  const wsAuth =
    props.resource.resourceType === ResourceType.WorkspaceService ||
    props.resource.resourceType === ResourceType.UserResource;

  const deleteCall = async () => {
    setLoading(LoadingState.Loading);
    try {
      let op = await apiCall(
        props.resource.resourcePath,
        HttpMethod.Delete,
        wsAuth ? workspaceCtx.workspaceApplicationIdURI : undefined,
        undefined,
        ResultType.JSON,
      );
      dispatch(addUpdateOperation(op.operation));
      props.onDismiss();
    } catch (err: any) {
      err.userMessage = "Failed to delete resource";
      setApiError(err);
      setLoading(LoadingState.Error);
    }
  };

  return (
    <Modal
      opened={true}
      onClose={() => props.onDismiss()}
      title="Delete Resource?"
      size={450}
    >
      <Text>
        Are you sure you want to permanently delete{" "}
        {props.resource.properties.display_name}?
      </Text>
      {loading === LoadingState.Ok && (
        <Group justify="flex-end" mt="md">
          <Button onClick={() => props.onDismiss()} variant="default">
            Cancel
          </Button>
          <Button onClick={() => deleteCall()} color={destructiveButtonColor}>
            Delete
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
