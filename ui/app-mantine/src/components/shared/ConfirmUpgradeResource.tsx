import { Alert, Button, Group, Loader, Modal, Select, Text } from "@mantine/core";
import React, { useContext, useState } from "react";
import { AvailableUpgrade, Resource } from "../../models/resource";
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

interface ConfirmUpgradeProps {
  resource: Resource;
  onDismiss: () => void;
}

export const ConfirmUpgradeResource: React.FunctionComponent<
  ConfirmUpgradeProps
> = (props: ConfirmUpgradeProps) => {
  const apiCall = useAuthApiCall();
  const [selectedVersion, setSelectedVersion] = useState("");
  const [apiError, setApiError] = useState({} as APIError);
  const [requestLoadingState, setRequestLoadingState] = useState(
    LoadingState.Ok,
  );
  const workspaceCtx = useContext(WorkspaceContext);
  const dispatch = useAppDispatch();

  const wsAuth =
    props.resource.resourceType === ResourceType.WorkspaceService ||
    props.resource.resourceType === ResourceType.UserResource;

  const upgradeCall = async () => {
    setRequestLoadingState(LoadingState.Loading);
    try {
      let body = { templateVersion: selectedVersion };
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
      err.userMessage = "Failed to upgrade resource";
      setApiError(err);
      setRequestLoadingState(LoadingState.Error);
    }
  };

  const getDropdownOptions = () => {
    const nonMajorUpgrades = props.resource.availableUpgrades.filter(
      (upgrade) => !upgrade.forceUpdateRequired,
    );
    return nonMajorUpgrades.map((upgrade: AvailableUpgrade) => ({
      value: upgrade.version,
      label: upgrade.version,
    }));
  };

  return (
    <Modal
      opened={true}
      onClose={() => props.onDismiss()}
      title="Upgrade Template Version?"
      size={450}
    >
      <Text>
        Are you sure you want upgrade the template version of{" "}
        {props.resource.properties.display_name} from version{" "}
        {props.resource.templateVersion}?
      </Text>
      {requestLoadingState === LoadingState.Ok && (
        <>
          <Alert color="yellow" mt="md">
            Upgrading the template version is irreversible.
          </Alert>
          <Group justify="flex-end" mt="md">
            <Select
              placeholder="Select Version"
              data={getDropdownOptions()}
              value={selectedVersion || null}
              onChange={(value) => setSelectedVersion(value || "")}
              w={125}
            />
            <Button disabled={!selectedVersion} onClick={() => upgradeCall()}>
              Upgrade
            </Button>
          </Group>
        </>
      )}
      {requestLoadingState === LoadingState.Loading && (
        <Group mt="md">
          <Loader size="sm" />
          <Text>Sending request...</Text>
        </Group>
      )}
      {requestLoadingState === LoadingState.Error && (
        <ExceptionLayout e={apiError} />
      )}
    </Modal>
  );
};
