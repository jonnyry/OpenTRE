import {
  Alert,
  Avatar,
  Box,
  Button,
  Card,
  Drawer,
  Group,
  Loader,
  Modal,
  Stack,
  Text,
  Textarea,
} from "@mantine/core";
import { IconBan, IconCheck, IconX } from "@tabler/icons-react";
import moment from "moment";
import React, { useCallback, useContext, useEffect, useState } from "react";
import { useNavigate, useParams } from "react-router-dom";
import { WorkspaceContext } from "../../../contexts/WorkspaceContext";
import { HttpMethod, useAuthApiCall } from "../../../hooks/useAuthApiCall";
import {
  AirlockFilesLinkValidStatus,
  AirlockRequest,
  AirlockRequestAction,
  AirlockRequestStatus,
  AirlockReviewDecision,
} from "../../../models/airlock";
import { ApiEndpoint } from "../../../models/apiEndpoints";
import { APIError } from "../../../models/exceptions";
import { destructiveButtonColor } from "../../../styles";
import { ExceptionLayout } from "../ExceptionLayout";
import { AirlockRequestFilesSection } from "./AirlockRequestFilesSection";
import { AirlockReviewRequest } from "./AirlockReviewRequest";

interface AirlockViewRequestProps {
  requests: AirlockRequest[];
  onUpdateRequest: (requests: AirlockRequest) => void;
}

const underlineStyle: React.CSSProperties = {
  borderBottom: "#f2f2f2 solid 1px",
};

const fieldItemStyle: React.CSSProperties = {
  alignItems: "center",
  display: "flex",
  height: 50,
  margin: "0px 5px",
};

const initials = (name?: string) =>
  (name || "")
    .split(" ")
    .map((n) => n[0])
    .filter(Boolean)
    .slice(0, 2)
    .join("");

interface FieldRowProps {
  label: string;
  style?: React.CSSProperties;
  children: React.ReactNode;
}

const FieldRow: React.FunctionComponent<FieldRowProps> = (props) => (
  <Group
    justify="space-between"
    wrap="nowrap"
    style={{ ...underlineStyle, ...props.style }}
  >
    <Box style={fieldItemStyle}>
      <b>{props.label}</b>
    </Box>
    <Box style={fieldItemStyle}>{props.children}</Box>
  </Group>
);

export const AirlockViewRequest: React.FunctionComponent<
  AirlockViewRequestProps
> = (props: AirlockViewRequestProps) => {
  const { requestId } = useParams();
  const [request, setRequest] = useState<AirlockRequest>();
  const [hideSubmitDialog, setHideSubmitDialog] = useState(true);
  const [reviewIsOpen, setReviewIsOpen] = useState(false);
  const [submitting, setSubmitting] = useState(false);
  const [submitError, setSubmitError] = useState(false);
  const [hideCancelDialog, setHideCancelDialog] = useState(true);
  const [hideRevokeDialog, setHideRevokeDialog] = useState(true);
  const [revoking, setRevoking] = useState(false);
  const [revokeError, setRevokeError] = useState(false);
  const [revokeReason, setRevokeReason] = useState("");
  const [apiError, setApiError] = useState({} as APIError);
  const workspaceCtx = useContext(WorkspaceContext);
  const apiCall = useAuthApiCall();
  const navigate = useNavigate();

  useEffect(() => {
    // Get the selected request from the router param and find in the requests prop
    let req = props.requests.find((r) => r.id === requestId) as AirlockRequest;

    // If not found, fetch it from the API
    if (!req) {
      apiCall(
        `${ApiEndpoint.Workspaces}/${workspaceCtx.workspace.id}/${ApiEndpoint.AirlockRequests}/${requestId}`,
        HttpMethod.Get,
        workspaceCtx.workspaceApplicationIdURI,
      ).then((result) => {
        const request = result.airlockRequest as AirlockRequest;
        request.allowedUserActions = result.allowedUserActions;
        setRequest(request);
      });
    } else {
      setRequest(req);
    }
    console.log(req);
  }, [
    apiCall,
    requestId,
    props.requests,
    workspaceCtx.workspace.id,
    workspaceCtx.workspaceApplicationIdURI,
  ]);

  const dismissPanel = useCallback(() => navigate("../"), [navigate]);

  // Submit an airlock request
  const submitRequest = useCallback(async () => {
    if (request && request.workspaceId) {
      setSubmitting(true);
      setSubmitError(false);
      try {
        const response = await apiCall(
          `${ApiEndpoint.Workspaces}/${request.workspaceId}/${ApiEndpoint.AirlockRequests}/${request.id}/${ApiEndpoint.AirlockSubmit}`,
          HttpMethod.Post,
          workspaceCtx.workspaceApplicationIdURI,
        );
        props.onUpdateRequest(response.airlockRequest);
        setHideSubmitDialog(true);
      } catch (err: any) {
        err.userMessage = "Error submitting airlock request";
        setApiError(err);
        setSubmitError(true);
      }
      setSubmitting(false);
    }
  }, [apiCall, request, props, workspaceCtx.workspaceApplicationIdURI]);

  // Cancel an airlock request
  const cancelRequest = useCallback(async () => {
    if (request && request.workspaceId) {
      setSubmitting(true);
      setSubmitError(false);
      try {
        const response = await apiCall(
          `${ApiEndpoint.Workspaces}/${request.workspaceId}/${ApiEndpoint.AirlockRequests}/${request.id}/${ApiEndpoint.AirlockCancel}`,
          HttpMethod.Post,
          workspaceCtx.workspaceApplicationIdURI,
        );
        props.onUpdateRequest(response.airlockRequest);
        setHideCancelDialog(true);
      } catch (err: any) {
        err.userMessage = "Error cancelling airlock request";
        setApiError(err);
        setSubmitError(true);
      }
      setSubmitting(false);
    }
  }, [apiCall, request, props, workspaceCtx.workspaceApplicationIdURI]);

  // Revoke an airlock request
  const revokeRequest = useCallback(async () => {
    if (request && request.workspaceId && revokeReason.trim()) {
      setRevoking(true);
      setRevokeError(false);
      try {
        const response = await apiCall(
          `${ApiEndpoint.Workspaces}/${request.workspaceId}/${ApiEndpoint.AirlockRequests}/${request.id}/${ApiEndpoint.AirlockRevoke}`,
          HttpMethod.Post,
          workspaceCtx.workspaceApplicationIdURI,
          { reason: revokeReason }
        );
        props.onUpdateRequest(response.airlockRequest);
        setHideRevokeDialog(true);
        setRevokeReason("");
      } catch (err: any) {
        err.userMessage = "Error revoking airlock request";
        setApiError(err);
        setRevokeError(true);
      }
      setRevoking(false);
    }
  }, [apiCall, request, props, workspaceCtx.workspaceApplicationIdURI, revokeReason]);

  // Render the panel footer along with buttons that the signed-in user is allowed to see according to the API
  const renderFooter = useCallback(() => {
    let footer = <></>;
    if (request) {
      footer = (
        <>
          {request.status === AirlockRequestStatus.Draft && (
            <Box style={{ marginTop: "10px", marginBottom: "10px" }}>
              <Alert>
                This request is currently in draft. Add a file to the request's
                storage container and submit when ready.
              </Alert>
            </Box>
          )}
          {request.statusMessage && (
            <Box style={{ marginTop: "10px", marginBottom: "10px" }}>
              <Alert color="red">{request.statusMessage}</Alert>
            </Box>
          )}
          <Group justify="flex-end">
            {request.allowedUserActions?.includes(
              AirlockRequestAction.Cancel,
            ) && (
              <Button
                onClick={() => {
                  setSubmitError(false);
                  setHideCancelDialog(false);
                }}
                color={destructiveButtonColor}
              >
                Cancel request
              </Button>
            )}
            {request.allowedUserActions?.includes(
              AirlockRequestAction.Submit,
            ) && (
              <Button
                onClick={() => {
                  setSubmitError(false);
                  setHideSubmitDialog(false);
                }}
              >
                Submit
              </Button>
            )}
            {request.allowedUserActions?.includes(
              AirlockRequestAction.Review,
            ) && (
              <Button onClick={() => setReviewIsOpen(true)}>Review</Button>
            )}
            {request.allowedUserActions?.includes(
              AirlockRequestAction.Revoke,
            ) && (
              <Button
                onClick={() => {
                  setRevokeError(false);
                  setRevokeReason("");
                  setHideRevokeDialog(false);
                }}
                color={destructiveButtonColor}
              >
                Revoke
              </Button>
            )}
          </Group>
        </>
      );
    }
    return footer;
  }, [request]);

  return (
    <>
      <Drawer
        title={request && request.title ? request.title : "View airlock request"}
        opened={true}
        onClose={dismissPanel}
        position="right"
        size="450px"
        closeButtonProps={{ "aria-label": "Close" }}
      >
        {request ? (
          <>
            <FieldRow label="Id" style={{ marginTop: "40px" }}>
              <p>{request.id}</p>
            </FieldRow>

            <FieldRow label="Creator">
              <Group gap={8} wrap="nowrap">
                <Avatar size={32} radius="xl">
                  {initials(request.createdBy?.name)}
                </Avatar>
                <Text size="sm">{request.createdBy?.name}</Text>
              </Group>
            </FieldRow>

            <FieldRow label="Type">
              <p>{request.type}</p>
            </FieldRow>

            <FieldRow label="Status">
              <p>{request.status.replace("_", " ")}</p>
            </FieldRow>

            <FieldRow label="Workspace">
              <p>{workspaceCtx.workspace?.properties?.display_name}</p>
            </FieldRow>

            <FieldRow label="Created">
              <p>{moment.unix(request.createdWhen).format("DD/MM/YYYY")}</p>
            </FieldRow>

            <FieldRow label="Updated">
              <p>{moment.unix(request.updatedWhen).fromNow()}</p>
            </FieldRow>

            <Box style={{ marginTop: "20px", ...underlineStyle }}>
              <Box style={fieldItemStyle}>
                <b>Business Justification</b>
              </Box>
            </Box>
            <Box>
              <Box style={fieldItemStyle}>
                <p>{request.businessJustification}</p>
              </Box>
            </Box>
            {AirlockFilesLinkValidStatus.includes(request.status) && (
              <>
                <Box style={{ marginTop: "20px", ...underlineStyle }}>
                  <Box style={fieldItemStyle}>
                    <b>Files</b>
                  </Box>
                </Box>
                <AirlockRequestFilesSection
                  request={request}
                  workspaceApplicationIdURI={
                    workspaceCtx.workspaceApplicationIdURI
                  }
                />
              </>
            )}
            {request.reviews && request.reviews.length > 0 && (
              <>
                <Box style={{ marginTop: "20px", marginBottom: "20px", ...underlineStyle }}>
                  <Box style={fieldItemStyle}>
                    <b>Reviews</b>
                  </Box>
                </Box>
                <Stack gap={20}>
                  {request.reviews.map((review, i) => {
                    return (
                      <Card key={i} withBorder padding="sm" aria-label="Review">
                        <Group justify="space-between" align="flex-start" wrap="nowrap">
                          <Stack gap={4}>
                            <Group gap={8} wrap="nowrap">
                              <Avatar size={24} radius="xl">
                                {initials(review.reviewer.name)}
                              </Avatar>
                              <Text size="xs" c="dimmed">
                                {moment.unix(review.dateCreated).fromNow()}
                              </Text>
                            </Group>
                            <Text size="sm" c="dimmed">
                              {review.decisionExplanation}
                            </Text>
                          </Stack>
                          <Group gap={4} wrap="nowrap">
                            {review.reviewDecision ===
                              AirlockReviewDecision.Approved && (
                              <>
                                <IconCheck
                                  aria-label="Approved"
                                  color="green"
                                  size={14}
                                />
                                Approved
                              </>
                            )}
                            {review.reviewDecision ===
                              AirlockReviewDecision.Rejected && (
                              <>
                                <IconX
                                  aria-label="Rejected"
                                  color="red"
                                  size={14}
                                />
                                Rejected
                              </>
                            )}
                            {review.reviewDecision ===
                              AirlockReviewDecision.Revoked && (
                              <>
                                <IconBan
                                  aria-label="Revoked"
                                  color="orange"
                                  size={14}
                                />
                                Revoked
                              </>
                            )}
                          </Group>
                        </Group>
                      </Card>
                    );
                  })}
                </Stack>
              </>
            )}
            {renderFooter()}
          </>
        ) : (
          <Group style={{ marginTop: "70px" }} justify="center">
            <Loader size="lg" />
            <Text>Loading...</Text>
          </Group>
        )}
        <Modal
          opened={!hideSubmitDialog}
          onClose={() => {
            setHideSubmitDialog(true);
            setSubmitError(false);
          }}
          title="Submit request?"
        >
          <Text>
            Make sure you have uploaded your file to the request's storage
            account before submitting.
          </Text>
          {submitError && <ExceptionLayout e={apiError} />}
          {submitting ? (
            <Group mt="md">
              <Loader size="lg" />
              <Text>Submitting...</Text>
            </Group>
          ) : (
            <Group justify="flex-end" mt="md">
              <Button
                variant="default"
                onClick={() => {
                  setHideSubmitDialog(true);
                  setSubmitError(false);
                }}
              >
                Cancel
              </Button>
              <Button onClick={submitRequest}>Submit</Button>
            </Group>
          )}
        </Modal>
        <Modal
          opened={!hideCancelDialog}
          onClose={() => {
            setHideCancelDialog(true);
            setSubmitError(false);
          }}
          title="Cancel Airlock Request?"
        >
          <Text>Are you sure you want to cancel this airlock request?</Text>
          {submitError && <ExceptionLayout e={apiError} />}
          {submitting ? (
            <Group mt="md">
              <Loader size="lg" />
              <Text>Cancelling...</Text>
            </Group>
          ) : (
            <Group justify="flex-end" mt="md">
              <Button
                variant="default"
                onClick={() => {
                  setHideCancelDialog(true);
                  setSubmitError(false);
                }}
              >
                Back
              </Button>
              <Button color={destructiveButtonColor} onClick={cancelRequest}>
                Cancel Request
              </Button>
            </Group>
          )}
        </Modal>
        <Modal
          opened={!hideRevokeDialog}
          onClose={() => {
            setHideRevokeDialog(true);
            setRevokeError(false);
            setRevokeReason("");
          }}
          title="Revoke Airlock Request?"
        >
          <Text>
            Are you sure you want to revoke this approved airlock request? This
            will prevent new download links from being generated, but existing
            links will remain valid until they expire.
          </Text>
          {revokeError && <ExceptionLayout e={apiError} />}
          {revoking ? (
            <Group mt="md">
              <Loader size="lg" />
              <Text>Revoking...</Text>
            </Group>
          ) : (
            <>
              <Textarea
                label="Reason for revocation (required)"
                rows={3}
                value={revokeReason}
                onChange={(e) => setRevokeReason(e.currentTarget.value || "")}
                placeholder="Please provide a reason for revoking this approved request (e.g., approved in error, security concerns identified)"
                required
              />
              <Group justify="flex-end" mt="md">
                <Button
                  variant="default"
                  onClick={() => {
                    setHideRevokeDialog(true);
                    setRevokeError(false);
                    setRevokeReason("");
                  }}
                >
                  Cancel
                </Button>
                <Button
                  color={destructiveButtonColor}
                  onClick={revokeRequest}
                  disabled={!revokeReason.trim()}
                >
                  Revoke Request
                </Button>
              </Group>
            </>
          )}
        </Modal>
        <Modal
          opened={reviewIsOpen}
          onClose={() => setReviewIsOpen(false)}
          withCloseButton={false}
          padding={0}
          size="lg"
        >
          <AirlockReviewRequest
            request={request}
            onUpdateRequest={props.onUpdateRequest}
            onReviewRequest={(request) => {
              props.onUpdateRequest(request);
              setReviewIsOpen(false);
            }}
            onClose={() => setReviewIsOpen(false)}
          />
        </Modal>
      </Drawer>
    </>
  );
};
