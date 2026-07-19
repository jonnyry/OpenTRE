import {
  ActionIcon,
  Alert,
  Box,
  Button,
  Group,
  Loader,
  Modal,
  Skeleton,
  Stack,
  Text,
  Textarea,
} from "@mantine/core";
import { IconCheck, IconX } from "@tabler/icons-react";
import { useCallback, useContext, useEffect, useState } from "react";
import { WorkspaceContext } from "../../../contexts/WorkspaceContext";
import { HttpMethod, useAuthApiCall } from "../../../hooks/useAuthApiCall";
import { AirlockRequest } from "../../../models/airlock";
import { ApiEndpoint } from "../../../models/apiEndpoints";
import { APIError } from "../../../models/exceptions";
import { destructiveButtonColor, successButtonColor } from "../../../styles";
import { ExceptionLayout } from "../ExceptionLayout";
import { UserResource } from "../../../models/userResource";
import { PowerStateBadge } from "../PowerStateBadge";
import { useComponentManager } from "../../../hooks/useComponentManager";
import {
  ComponentAction,
  Resource,
  VMPowerStates,
} from "../../../models/resource";
import {
  actionsDisabledStates,
  failedStates,
  inProgressStates,
  successStates,
} from "../../../models/operation";
import { useAppDispatch } from "../../../hooks/customReduxHooks";
import { addUpdateOperation } from "../notifications/operationsSlice";
import { StatusBadge } from "../StatusBadge";
import vmImage from "../../../assets/virtual_machine.svg";
import { useAccount, useMsal } from "@azure/msal-react";

interface AirlockReviewRequestProps {
  request: AirlockRequest | undefined;
  onUpdateRequest: (request: AirlockRequest) => void;
  onReviewRequest: (request: AirlockRequest) => void;
  onClose: () => void;
}

export const AirlockReviewRequest: React.FunctionComponent<
  AirlockReviewRequestProps
> = (props: AirlockReviewRequestProps) => {
  const [request, setRequest] = useState<AirlockRequest>();
  const [reviewExplanation, setReviewExplanation] = useState("");
  const [reviewing, setReviewing] = useState(false);
  const [reviewError, setReviewError] = useState(false);
  const [reviewResourcesConfigured, setReviewResourcesConfigured] =
    useState(false);
  const [reviewResourceStatus, setReviewResourceStatus] = useState<
    "notCreated" | "creating" | "created" | "failed"
  >();
  const [reviewResourceError, setReviewResourceError] = useState(false);
  const [apiError, setApiError] = useState({} as APIError);
  const [proceedToReview, setProceedToReview] = useState(false);
  const [reviewResource, setReviewResource] = useState<UserResource>();
  const [reviewWorkspaceScope, setReviewWorkspaceScope] = useState<string>();
  const [otherReviewers, setOtherReviewers] = useState<Array<string>>();
  const [showApproveConfirmation, setShowApproveConfirmation] = useState(false);
  const [showRejectConfirmation, setShowRejectConfirmation] = useState(false);
  const workspaceCtx = useContext(WorkspaceContext);
  const apiCall = useAuthApiCall();
  const dispatch = useAppDispatch();
  const { accounts } = useMsal();
  const account = useAccount(accounts[0] || {});

  useEffect(() => setRequest(props.request), [props.request]);

  // Check if Review Resources are configured for the current workspace
  useEffect(() => {
    if (
      request &&
      workspaceCtx.workspace?.properties.airlock_review_config &&
      workspaceCtx.workspace?.properties.airlock_review_config[request.type]
    ) {
      setReviewResourcesConfigured(true);
    } else {
      setReviewResourcesConfigured(false);
    }
  }, [request, workspaceCtx]);

  // Get the review user resource if present in the airlock request
  useEffect(() => {
    const getReviewUserResource = async (userId: string) => {
      setReviewResourceError(false);
      try {
        // Find the user's resource
        const reviewWorkspaceId =
          request?.reviewUserResources[userId].workspaceId;
        const reviewServiceId =
          request?.reviewUserResources[userId].workspaceServiceId;
        const reviewResourceId =
          request?.reviewUserResources[userId].userResourceId;

        // First fetch the scope for the review resource workspace if different to the airlock request workspace
        let scopeId;
        if (reviewWorkspaceId !== workspaceCtx.workspace.id) {
          scopeId = (
            await apiCall(
              `${ApiEndpoint.Workspaces}/${reviewWorkspaceId}/scopeid`,
              HttpMethod.Get,
            )
          ).workspaceAuth.scopeId;
          if (!scopeId) {
            throw Error(
              "Unable to get scope_id from review resource workspace - authentication not set up.",
            );
          }
        } else {
          scopeId = workspaceCtx.workspaceApplicationIdURI;
        }
        setReviewWorkspaceScope(scopeId);

        // Get the review user resource
        const resource = (
          await apiCall(
            `${ApiEndpoint.Workspaces}/${reviewWorkspaceId}/${ApiEndpoint.WorkspaceServices}/${reviewServiceId}/${ApiEndpoint.UserResources}/${reviewResourceId}`,
            HttpMethod.Get,
            scopeId,
          )
        ).userResource;
        setReviewResource(resource);
      } catch (err: any) {
        err.userMessage = "Error retrieving resource";
        setApiError(err);
        setReviewResourceError(true);
      }
    };
    if (reviewResourcesConfigured && account && request) {
      const userId = account.localAccountId.split(".")[0];
      if (userId in request.reviewUserResources) {
        getReviewUserResource(userId);
      } else {
        setReviewResourceStatus("notCreated");
      }
      const otherReviewers = Object.keys(request.reviewUserResources).filter(
        (id) => id !== userId,
      );
      setOtherReviewers(otherReviewers);
    }
  }, [
    apiCall,
    request,
    workspaceCtx.workspace.id,
    workspaceCtx.workspaceApplicationIdURI,
    reviewResourcesConfigured,
    account,
  ]);

  // Get the latest updates to the review resource to track deployment
  const latestUpdate = useComponentManager(
    reviewResource,
    (r: Resource) => {
      setReviewResource(r as UserResource);
    },
    () => {
      setReviewResource({} as UserResource);
    },
    reviewWorkspaceScope, // Pass this so component manager knows it might be different to the workspace context
  );

  // Set the review resource status
  useEffect(() => {
    if (reviewResource && latestUpdate) {
      if (
        inProgressStates.includes(latestUpdate.operation?.status) ||
        inProgressStates.includes(reviewResource.deploymentStatus)
      ) {
        setReviewResourceStatus("creating");
      } else if (
        failedStates.includes(latestUpdate.operation?.status) ||
        failedStates.includes(reviewResource.deploymentStatus)
      ) {
        setReviewResourceStatus("failed");
        const err = new Error(latestUpdate.operation?.message) as any;
        err.userMessage =
          "An issue occurred while deploying the review resource.";
        setApiError(new Error(latestUpdate.operation?.message));
        setReviewResourceError(true);
      } else if (
        successStates.includes(latestUpdate.operation?.status) ||
        successStates.includes(reviewResource.deploymentStatus)
      ) {
        setReviewResourceStatus("created");
      }
    }
  }, [latestUpdate, reviewResource, request]);

  // Create a review resource
  const createReviewResource = useCallback(async () => {
    setReviewResourceError(false);
    setReviewResourceStatus("creating");
    try {
      const response = await apiCall(
        `${ApiEndpoint.Workspaces}/${workspaceCtx.workspace.id}/${ApiEndpoint.AirlockRequests}/${request?.id}/${ApiEndpoint.AirlockCreateReviewResource}`,
        HttpMethod.Post,
        workspaceCtx.workspaceApplicationIdURI,
      );
      dispatch(addUpdateOperation(response.operation));
      props.onUpdateRequest(response.airlockRequest);
    } catch (err: any) {
      err.userMessage = "Error creating review resource";
      setApiError(err);
      setReviewResourceError(true);
      setReviewResourceStatus("failed");
    }
  }, [
    apiCall,
    workspaceCtx.workspaceApplicationIdURI,
    request?.id,
    workspaceCtx.workspace.id,
    dispatch,
    props,
  ]);

  // Review an airlock request
  const reviewRequest = useCallback(
    async (isApproved: boolean) => {
      if (request && reviewExplanation) {
        setReviewing(true);
        setReviewError(false);
        try {
          const review = {
            approval: isApproved,
            decisionExplanation: reviewExplanation,
          };
          const response = await apiCall(
            `${ApiEndpoint.Workspaces}/${request.workspaceId}/${ApiEndpoint.AirlockRequests}/${request.id}/${ApiEndpoint.AirlockReview}`,
            HttpMethod.Post,
            workspaceCtx.workspaceApplicationIdURI,
            review,
          );
          props.onReviewRequest(response.airlockRequest);
        } catch (err: any) {
          err.userMessage = "Error reviewing airlock request";
          setApiError(err);
          setReviewError(true);
        }
        setReviewing(false);
      }
    },
    [
      apiCall,
      request,
      workspaceCtx.workspaceApplicationIdURI,
      reviewExplanation,
      props,
    ],
  );

  let statusBadge = <Skeleton height={20} width={120} />;
  let action = <Loader size="sm" style={{ marginRight: 20 }} />;

  // Get connection property for review userResource
  let connectUri = "";
  if (reviewResource?.properties && reviewResource.properties.connection_uri) {
    connectUri = reviewResource.properties.connection_uri;
  }

  // Determine whether or not to show connect button or re-deploy
  let resourceNotConnectable = true;
  if (reviewResource) {
    resourceNotConnectable =
      latestUpdate.componentAction === ComponentAction.Lock ||
      actionsDisabledStates.includes(reviewResource.deploymentStatus) ||
      !reviewResource.isEnabled ||
      (reviewResource.azureStatus?.powerState &&
        reviewResource.azureStatus.powerState !== VMPowerStates.Running) ||
      !connectUri;
  }

  // Determine the relevant actions and status to show
  switch (reviewResourceStatus) {
    case "creating":
      statusBadge = (
        <StatusBadge
          resource={reviewResource}
          status={latestUpdate.operation?.status}
        />
      );
      break;
    case "notCreated":
      statusBadge = <small>Not created</small>;
      action = <Button onClick={createReviewResource}>Create</Button>;
      break;
    case "failed":
      statusBadge = (
        <StatusBadge
          resource={reviewResource}
          status={latestUpdate.operation?.status}
        />
      );
      action = <Button onClick={createReviewResource}>Retry</Button>;
      break;
    case "created":
      statusBadge = (
        <PowerStateBadge state={reviewResource?.azureStatus.powerState} />
      );
      if (resourceNotConnectable) {
        action = (
          <Button onClick={createReviewResource} title="Re-deploy resource">
            Re-deploy
          </Button>
        );
      } else {
        action = (
          <Button
            onClick={() => window.open(connectUri)}
            title="Connect to resource"
          >
            View data
          </Button>
        );
      }
      break;
  }

  const currentStep = !proceedToReview ? (
    <>
      <p>
        To securely review the request's data, you need to create a review VM.
        Click "Create" and a VM will be created with the data automatically
        downloaded onto it. Once you've viewed the data, click "Proceed to
        review" to make your decision.
      </p>
      {reviewResourcesConfigured ? (
        <>
          <Group
            justify="space-between"
            style={{
              marginTop: 20,
              marginBottom: 20,
              padding: 20,
              backgroundColor: "var(--mantine-color-gray-1)",
            }}
          >
            <Group style={{ alignItems: "center" }}>
              <img src={vmImage} alt="Virtual machine" width="50" />
              <div style={{ marginLeft: 20 }}>
                <h3 style={{ marginTop: 0, marginBottom: 2 }}>Review VM</h3>
                {statusBadge}
              </div>
            </Group>
            <Box style={{ display: "flex", alignItems: "center" }}>{action}</Box>
          </Group>
          {otherReviewers && otherReviewers.length > 0 && (
            <Alert color="blue">
              {otherReviewers.length === 1 ? (
                <>
                  <b>1</b> other person is reviewing this request.
                </>
              ) : (
                <>
                  <b>{otherReviewers.length}</b> other people are reviewing this
                  request.
                </>
              )}
            </Alert>
          )}
          {reviewResourceError && <ExceptionLayout e={apiError} />}
        </>
      ) : (
        <>
          <Alert color="orange">
            It looks like review VMs aren't set up in your workspace. Please
            contact your Workspace Owner.
          </Alert>
        </>
      )}
      <Group justify="flex-end" mt="md">
        <Button variant="default" onClick={props.onClose}>
          Cancel
        </Button>
        <Button onClick={() => setProceedToReview(true)}>
          Proceed to review
        </Button>
      </Group>
    </>
  ) : (
    <>
      <Textarea
        label="Reason for decision"
        placeholder="Please provide a brief explanation of your decision."
        value={reviewExplanation}
        onChange={(e) => setReviewExplanation(e.currentTarget.value || "")}
        rows={6}
        required
      />
      {reviewError && <ExceptionLayout e={apiError} />}
      {reviewing ? (
        <Group mt="md">
          <Loader size="lg" />
          <Text>Submitting review...</Text>
        </Group>
      ) : (
        <Group justify="space-between" mt="md">
          <Button variant="default" onClick={() => setProceedToReview(false)}>
            Back
          </Button>
          <Group>
            <Button
              leftSection={<IconX size={16} />}
              onClick={() => setShowRejectConfirmation(true)}
              color={destructiveButtonColor}
              disabled={reviewExplanation.length <= 0}
            >
              Reject
            </Button>
            <Button
              leftSection={<IconCheck size={16} />}
              onClick={() => setShowApproveConfirmation(true)}
              color={successButtonColor}
              disabled={reviewExplanation.length <= 0}
            >
              Approve
            </Button>
          </Group>
        </Group>
      )}
    </>
  );

  return (
    <>
      <Group
        justify="space-between"
        style={{
          borderTop: "4px solid var(--mantine-color-brand-6)",
          padding: "12px 12px 14px 24px",
        }}
      >
        <Text fw={600} size="xl" id={`title-${request?.id}`}>
          Review: {request?.title}
        </Text>
        <ActionIcon
          variant="subtle"
          aria-label="Close popup modal"
          onClick={props.onClose}
        >
          <IconX size={18} />
        </ActionIcon>
      </Group>
      <Stack style={{ padding: "0 24px 24px 24px" }}>{currentStep}</Stack>

      {/* Approve Confirmation Dialog */}
      <Modal
        opened={showApproveConfirmation}
        onClose={() => setShowApproveConfirmation(false)}
        title="Approve Airlock Request?"
      >
        <Text>
          Are you sure you want to approve "{request?.title}"? This will allow
          the data to be downloaded.
        </Text>
        <Group justify="flex-end" mt="md">
          <Button variant="default" onClick={() => setShowApproveConfirmation(false)}>
            Cancel
          </Button>
          <Button
            color={successButtonColor}
            onClick={() => {
              setShowApproveConfirmation(false);
              reviewRequest(true);
            }}
          >
            Yes, Approve
          </Button>
        </Group>
      </Modal>

      {/* Reject Confirmation Dialog */}
      <Modal
        opened={showRejectConfirmation}
        onClose={() => setShowRejectConfirmation(false)}
        title="Reject Airlock Request?"
      >
        <Text>Are you sure you want to reject "{request?.title}"?</Text>
        <Group justify="flex-end" mt="md">
          <Button variant="default" onClick={() => setShowRejectConfirmation(false)}>
            Cancel
          </Button>
          <Button
            color={destructiveButtonColor}
            onClick={() => {
              setShowRejectConfirmation(false);
              reviewRequest(false);
            }}
          >
            Yes, Reject
          </Button>
        </Group>
      </Modal>
    </>
  );
};
