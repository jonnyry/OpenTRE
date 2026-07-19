import {
  Box,
  Button,
  Card,
  Drawer,
  Group,
  Loader,
  Modal,
  Stack,
  Text,
  TextInput,
  Textarea,
} from "@mantine/core";
import { IconBox, IconDownload, IconUpload } from "@tabler/icons-react";
import { useCallback, useContext, useEffect, useState } from "react";
import { useNavigate } from "react-router-dom";
import { WorkspaceContext } from "../../../contexts/WorkspaceContext";
import { HttpMethod, useAuthApiCall } from "../../../hooks/useAuthApiCall";
import {
  AirlockRequest,
  AirlockRequestType,
  NewAirlockRequest,
} from "../../../models/airlock";
import { ApiEndpoint } from "../../../models/apiEndpoints";
import { APIError } from "../../../models/exceptions";
import { ExceptionLayout } from "../ExceptionLayout";

interface AirlockNewRequestProps {
  onCreateRequest: (request: AirlockRequest) => void;
}

export const AirlockNewRequest: React.FunctionComponent<
  AirlockNewRequestProps
> = (props: AirlockNewRequestProps) => {
  const [newRequest, setNewRequest] = useState<NewAirlockRequest>(
    {} as NewAirlockRequest,
  );
  const [requestValid, setRequestValid] = useState(false);
  const [hideCreateDialog, setHideCreateDialog] = useState(true);
  const [creating, setCreating] = useState(false);
  const [createError, setCreateError] = useState(false);
  const [apiCreateError, setApiSubmitError] = useState({} as APIError);
  const navigate = useNavigate();
  const workspaceCtx = useContext(WorkspaceContext);
  const apiCall = useAuthApiCall();

  const onChangetitle = useCallback(
    (newValue?: string) => {
      setNewRequest((request) => {
        return {
          ...request,
          title: newValue || "",
        };
      });
    },
    [setNewRequest],
  );

  const onChangeBusinessJustification = useCallback(
    (newValue?: string) => {
      setNewRequest((request) => {
        return {
          ...request,
          businessJustification: newValue || "",
        };
      });
    },
    [setNewRequest],
  );

  useEffect(
    () =>
      setRequestValid(
        newRequest.title?.length > 0 &&
          newRequest.businessJustification?.length > 0,
      ),
    [newRequest, setRequestValid],
  );

  // Submit Airlock request to API
  const create = useCallback(async () => {
    if (requestValid) {
      setCreating(true);
      setCreateError(false);
      try {
        const response = await apiCall(
          `${ApiEndpoint.Workspaces}/${workspaceCtx.workspace.id}/${ApiEndpoint.AirlockRequests}`,
          HttpMethod.Post,
          workspaceCtx.workspaceApplicationIdURI,
          newRequest,
        );
        props.onCreateRequest(response.airlockRequest);
        setHideCreateDialog(true);
      } catch (err: any) {
        err.userMessage = "Error submitting airlock request";
        setApiSubmitError(err);
        setCreateError(true);
      }
      setCreating(false);
    }
  }, [apiCall, newRequest, props, workspaceCtx, requestValid]);

  const dismissPanel = useCallback(() => navigate("../"), [navigate]);

  let renderFooter = () => {
    if (!newRequest.type) return <></>;
    return (
      <Group justify="flex-end" mt="lg">
        <Button
          variant="default"
          onClick={() => setNewRequest({} as NewAirlockRequest)}
        >
          Back
        </Button>
        <Button
          onClick={() => setHideCreateDialog(false)}
          disabled={!requestValid}
        >
          Create
        </Button>
      </Group>
    );
  };

  let title: string;
  let currentStep = <></>;

  // Render current step depending on whether type has been selected
  if (!newRequest.type) {
    title = "New airlock request";
    currentStep = (
      <Stack style={{ marginTop: "40px" }} gap={20}>
        <Card
          withBorder
          padding="lg"
          aria-label="Import"
          onClick={() =>
            setNewRequest({
              type: AirlockRequestType.Import,
            } as NewAirlockRequest)
          }
          style={{ cursor: "pointer" }}
        >
          <Group wrap="nowrap" align="flex-start">
            <Box
              style={{
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
                width: 60,
                height: 60,
                backgroundColor: "#f3f2f1",
                borderRadius: 4,
              }}
            >
              <IconDownload size={32} color="var(--mantine-color-brand-6)" />
            </Box>
            <Stack gap={2}>
              <Text fw={600}>Import</Text>
              <Text size="sm" c="dimmed">
                Import files into a workspace from outside of the TRE.
              </Text>
            </Stack>
          </Group>
        </Card>

        <Card
          withBorder
          padding="lg"
          aria-label="Export"
          onClick={() =>
            setNewRequest({
              type: AirlockRequestType.Export,
            } as NewAirlockRequest)
          }
          style={{ cursor: "pointer" }}
        >
          <Group wrap="nowrap" align="flex-start">
            <Box
              style={{
                display: "flex",
                alignItems: "center",
                justifyContent: "center",
                width: 60,
                height: 60,
                backgroundColor: "#f3f2f1",
                borderRadius: 4,
              }}
            >
              <IconUpload size={32} color="var(--mantine-color-brand-6)" />
            </Box>
            <Stack gap={2}>
              <Text fw={600}>Export</Text>
              <Text size="sm" c="dimmed">
                Export files from a workspace to the outside world.
              </Text>
            </Stack>
          </Group>
        </Card>
      </Stack>
    );
  } else {
    title = `New airlock ${newRequest.type} request`;
    currentStep = (
      <Stack style={{ marginTop: "40px" }} gap={20}>
        <TextInput
          label="Title"
          placeholder="Enter a request title."
          value={newRequest.title || ""}
          onChange={(e) => onChangetitle(e.currentTarget.value)}
          required
        />
        <Textarea
          label="Business Justification"
          placeholder="Enter a justification for your request."
          value={newRequest.businessJustification || ""}
          onChange={(e) => onChangeBusinessJustification(e.currentTarget.value)}
          rows={10}
          required
        />
      </Stack>
    );
  }

  return (
    <Drawer
      title={title}
      opened={true}
      onClose={dismissPanel}
      position="right"
      size="450px"
      closeButtonProps={{ "aria-label": "Close" }}
    >
      <h4 style={{ fontWeight: "400", marginTop: 5 }}>
        <IconBox
          size={22}
          style={{
            marginRight: "8px",
            verticalAlign: "bottom",
          }}
        />
        {workspaceCtx.workspace?.properties?.display_name}
      </h4>
      {currentStep}
      {renderFooter()}
      <Modal
        opened={!hideCreateDialog}
        onClose={() => setHideCreateDialog(true)}
        title="Create request?"
      >
        <Text>Are you sure you want to create this request?</Text>
        {createError && <ExceptionLayout e={apiCreateError} />}
        {creating ? (
          <Group mt="md">
            <Loader size="sm" />
            <Text>Creating...</Text>
          </Group>
        ) : (
          <Group justify="flex-end" mt="md">
            <Button onClick={create}>Create</Button>
            <Button variant="default" onClick={() => setHideCreateDialog(true)}>
              Cancel
            </Button>
          </Group>
        )}
      </Modal>
    </Drawer>
  );
};
