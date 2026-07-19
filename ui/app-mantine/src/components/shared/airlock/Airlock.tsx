import React, { useCallback, useContext, useEffect, useState } from "react";
import {
  Avatar,
  Box,
  Button,
  Group,
  Menu,
  Skeleton,
  Stack,
  Table,
  Text,
  Title,
} from "@mantine/core";
import {
  IconArrowsSort,
  IconCheck,
  IconChevronDown,
  IconChevronUp,
  IconFile,
  IconFileTypeDoc,
  IconFileTypePdf,
  IconFileTypeXls,
  IconFileTypeZip,
  IconFilter,
  IconFilterOff,
  IconFolderOpen,
  IconPhoto,
  IconPlus,
  IconRefresh,
  IconUserCheck,
  IconUserEdit,
} from "@tabler/icons-react";
import { HttpMethod, useAuthApiCall } from "../../../hooks/useAuthApiCall";
import { ApiEndpoint } from "../../../models/apiEndpoints";
import { WorkspaceContext } from "../../../contexts/WorkspaceContext";
import {
  AirlockRequest,
  AirlockRequestAction,
  AirlockRequestStatus,
  AirlockRequestType,
} from "../../../models/airlock";
import moment from "moment";
import { Route, Routes, useNavigate } from "react-router-dom";
import { AirlockViewRequest } from "./AirlockViewRequest";
import { LoadingState } from "../../../models/loadingState";
import { APIError } from "../../../models/exceptions";
import { ExceptionLayout } from "../ExceptionLayout";
import { AirlockNewRequest } from "./AirlockNewRequest";
import { WorkspaceRoleName } from "../../../models/roleNames";
import { useAccount, useMsal } from "@azure/msal-react";

interface QuickFilter {
  key: string;
  text: string;
  icon: React.ElementType;
  onClick: () => void;
}

// Pick a file-type icon based on the file's extension. This is a visual nicety
// only - fall back to a generic file icon for anything not covered here.
const getFileTypeIcon = (fileName: string): React.ElementType => {
  const ext = fileName.split(".").pop()?.toLowerCase();
  switch (ext) {
    case "pdf":
      return IconFileTypePdf;
    case "doc":
    case "docx":
      return IconFileTypeDoc;
    case "xls":
    case "xlsx":
    case "csv":
      return IconFileTypeXls;
    case "zip":
    case "gz":
    case "7z":
    case "rar":
      return IconFileTypeZip;
    case "png":
    case "jpg":
    case "jpeg":
    case "gif":
    case "bmp":
    case "svg":
      return IconPhoto;
    default:
      return IconFile;
  }
};

const initials = (name?: string) =>
  (name || "")
    .split(" ")
    .map((n) => n[0])
    .filter(Boolean)
    .slice(0, 2)
    .join("");

export const Airlock: React.FunctionComponent = () => {
  const [airlockRequests, setAirlockRequests] = useState(
    [] as AirlockRequest[],
  );
  const [orderBy, setOrderBy] = useState("updatedWhen");
  const [orderAscending, setOrderAscending] = useState(false);
  const [filters, setFilters] = useState(new Map<string, string>());
  const [showMyRequestsOnly, setShowMyRequestsOnly] = useState(false);
  const [loadingState, setLoadingState] = useState(LoadingState.Loading);
  const [apiError, setApiError] = useState<APIError>();
  const workspaceCtx = useContext(WorkspaceContext);
  const apiCall = useAuthApiCall();
  const navigate = useNavigate();
  const { accounts } = useMsal();
  const account = useAccount(accounts[0] || {});

  // Get the airlock request data from API
  const getAirlockRequests = useCallback(async () => {
    setApiError(undefined);
    setLoadingState(LoadingState.Loading);

    try {
      let requests: AirlockRequest[];
      if (workspaceCtx.workspace) {
        // Add any selected filters and orderBy
        let query = "?";
        filters.forEach((value, key) => {
          query += `${key}=${value}&`;
        });
        if (orderBy) {
          query += `order_by=${orderBy}&order_ascending=${orderAscending}&`;
        }

        // Call the Airlock requests API
        const result = await apiCall(
          `${ApiEndpoint.Workspaces}/${workspaceCtx.workspace.id}/${ApiEndpoint.AirlockRequests}${query.slice(0, -1)}`,
          HttpMethod.Get,
          workspaceCtx.workspaceApplicationIdURI,
        );

        // Map the inner requests and the allowed user actions to state
        requests = result.airlockRequests.map(
          (r: {
            airlockRequest: AirlockRequest;
            allowedUserActions: Array<AirlockRequestAction>;
          }) => {
            const request = r.airlockRequest;
            request.allowedUserActions = r.allowedUserActions;
            return request;
          },
        );
      } else {
        // TODO: Get all requests across workspaces
        requests = [];
      }

      setAirlockRequests(requests);
      setLoadingState(LoadingState.Ok);
    } catch (err: any) {
      err.userMessage = "Error fetching airlock requests";
      setApiError(err);
      setLoadingState(LoadingState.Error);
    }
  }, [
    apiCall,
    workspaceCtx.workspace,
    workspaceCtx.workspaceApplicationIdURI,
    filters,
    orderBy,
    orderAscending,
  ]);

  // Fetch new requests on first load and whenever filters/orderBy selection changes
  useEffect(() => {
    getAirlockRequests();
  }, [filters, orderBy, orderAscending, getAirlockRequests]);

  const orderRequests = (columnKey: string) => {
    setOrderBy((o) => {
      // If already selected, invert ordering
      if (o === columnKey) {
        setOrderAscending((previous) => !previous);
        return columnKey;
      }
      return columnKey;
    });
  };

  const toggleFilter = (columnKey: string, option: string) => {
    setFilters((f) => {
      const newFilters = new Map(f);
      if (newFilters.get(columnKey) === option) {
        newFilters.delete(columnKey);
      } else {
        newFilters.set(columnKey, option);
      }
      return newFilters;
    });
  };

  const renderSortIcon = (columnKey: string) => {
    if (orderBy !== columnKey) return null;
    return orderAscending ? (
      <IconChevronUp size={14} />
    ) : (
      <IconChevronDown size={14} />
    );
  };

  // Column header with a menu offering sort + filter-by-value options
  const renderFilterableHeader = (
    columnKey: string,
    label: string,
    options: string[],
  ) => (
    <Menu shadow="md" position="bottom-start" withinPortal>
      <Menu.Target>
        <Group gap={4} wrap="nowrap" style={{ cursor: "pointer" }}>
          <Text fw={600} size="sm">
            {label}
          </Text>
          {renderSortIcon(columnKey)}
          {filters.has(columnKey) && <IconFilter size={14} />}
        </Group>
      </Menu.Target>
      <Menu.Dropdown>
        <Menu.Item
          leftSection={<IconArrowsSort size={16} />}
          onClick={() => orderRequests(columnKey)}
        >
          Sort
        </Menu.Item>
        <Menu trigger="hover" position="right-start" withinPortal>
          <Menu.Target>
            <Menu.Item leftSection={<IconFilter size={16} />}>
              Filter
            </Menu.Item>
          </Menu.Target>
          <Menu.Dropdown>
            {options.map((option) => (
              <Menu.Item
                key={option}
                leftSection={
                  filters.get(columnKey) === option ? (
                    <IconCheck size={16} />
                  ) : (
                    <Box w={16} />
                  )
                }
                onClick={() => toggleFilter(columnKey, option)}
              >
                {option}
              </Menu.Item>
            ))}
          </Menu.Dropdown>
        </Menu>
      </Menu.Dropdown>
    </Menu>
  );

  // Column header that is sortable only (no filter options)
  const renderSortableHeader = (columnKey: string, label: string) => (
    <Group
      gap={4}
      wrap="nowrap"
      style={{ cursor: "pointer" }}
      onClick={() => orderRequests(columnKey)}
    >
      <Text fw={600} size="sm">
        {label}
      </Text>
      {renderSortIcon(columnKey)}
    </Group>
  );

  const renderRequestIcon = (request: AirlockRequest) => {
    if (request.status === AirlockRequestStatus.Draft) {
      return <IconFolderOpen size={16} style={{ verticalAlign: "middle" }} />;
    }
    if (request.files?.length > 0 && request.files[0].name) {
      const FileIcon = getFileTypeIcon(request.files[0].name);
      return <FileIcon size={16} />;
    }
    return <IconFile size={16} style={{ verticalAlign: "middle" }} />;
  };

  const handleNewRequest = async (newRequest: AirlockRequest) => {
    await getAirlockRequests();
    navigate(`/workspaces/${newRequest.workspaceId}/requests/${newRequest.id}`);
  };

  const quickFilters: QuickFilter[] = [
    {
      key: "reset",
      text: "Clear filters",
      icon: IconFilterOff,
      onClick: () => setFilters(new Map()),
    },
  ];

  // If we can access the user's msal account, give option to filter by their user id
  if (account) {
    quickFilters.unshift({
      key: "myRequests",
      text: "My requests",
      icon: IconUserEdit,
      onClick: () => {
        setShowMyRequestsOnly(!showMyRequestsOnly);
        setFilters(new Map());
      },
    });
  }

  // Only show "Awaiting my review" filter if user in airlock manager role
  if (workspaceCtx.roles?.includes(WorkspaceRoleName.AirlockManager)) {
    quickFilters.unshift({
      key: "awaitingMyReview",
      text: "Awaiting my review",
      icon: IconUserCheck,
      // Currently we don't have assigned reviewers so this will be all requests in review status
      onClick: () => setFilters(new Map([["status", "in_review"]])),
    });
  }

  const displayedRequests =
    showMyRequestsOnly && account
      ? airlockRequests.filter(
          (r) => r.createdBy?.id === account.localAccountId.split(".")[0],
        )
      : airlockRequests;

  return (
    <>
      <Stack className="tre-panel">
        <Group justify="space-between" wrap="nowrap">
          <Title order={1} mb={0} mr={30}>
            Airlock
          </Title>
          <Group style={{ flex: 1 }} aria-label="Quick filters">
            {quickFilters.map((f) => (
              <Button
                key={f.key}
                variant="subtle"
                size="sm"
                leftSection={<f.icon size={16} />}
                onClick={f.onClick}
              >
                {f.text}
              </Button>
            ))}
          </Group>
          <Button
            variant="subtle"
            leftSection={<IconRefresh size={16} />}
            onClick={() => getAirlockRequests()}
          >
            Refresh
          </Button>
          <Button
            variant="subtle"
            leftSection={<IconPlus size={16} />}
            onClick={() => navigate("new")}
          >
            New request
          </Button>
        </Group>
      </Stack>
      {apiError && <ExceptionLayout e={apiError} />}
      <div className="tre-resource-panel" style={{ padding: "0px" }}>
        <Table className="tre-table" highlightOnHover>
          <Table.Thead>
            <Table.Tr>
              <Table.Th style={{ width: 30 }}></Table.Th>
              <Table.Th>
                <Text fw={600} size="sm">
                  Title
                </Text>
              </Table.Th>
              <Table.Th>
                <Text fw={600} size="sm">
                  Creator
                </Text>
              </Table.Th>
              <Table.Th>
                {renderFilterableHeader(
                  "type",
                  "Type",
                  Object.values(AirlockRequestType),
                )}
              </Table.Th>
              <Table.Th>
                {renderFilterableHeader(
                  "status",
                  "Status",
                  Object.values(AirlockRequestStatus),
                )}
              </Table.Th>
              <Table.Th>{renderSortableHeader("createdTime", "Created")}</Table.Th>
              <Table.Th>{renderSortableHeader("updatedWhen", "Updated")}</Table.Th>
            </Table.Tr>
          </Table.Thead>
          <Table.Tbody>
            {loadingState === LoadingState.Loading
              ? Array.from({ length: 5 }).map((_, i) => (
                  <Table.Tr key={i}>
                    <Table.Td colSpan={7}>
                      <Skeleton height={20} />
                    </Table.Td>
                  </Table.Tr>
                ))
              : displayedRequests.map((request) => (
                  <Table.Tr
                    key={request.id}
                    onClick={() => navigate(request.id)}
                    style={{ cursor: "pointer" }}
                  >
                    <Table.Td>{renderRequestIcon(request)}</Table.Td>
                    <Table.Td>{request.title}</Table.Td>
                    <Table.Td>
                      <Group gap={6} wrap="nowrap">
                        <Avatar size={24} radius="xl">
                          {initials(request.createdBy?.name)}
                        </Avatar>
                        <Text size="sm">{request.createdBy?.name}</Text>
                      </Group>
                    </Table.Td>
                    <Table.Td>{request.type}</Table.Td>
                    <Table.Td>{request.status.replace("_", " ")}</Table.Td>
                    <Table.Td>
                      {moment.unix(request.createdWhen).format("DD/MM/YYYY")}
                    </Table.Td>
                    <Table.Td>
                      {moment.unix(request.updatedWhen).fromNow()}
                    </Table.Td>
                  </Table.Tr>
                ))}
          </Table.Tbody>
        </Table>
        {airlockRequests.length === 0 &&
          loadingState !== LoadingState.Loading && (
            <div
              style={{ textAlign: "center", padding: "50px 10px 100px 10px" }}
            >
              <h4>No requests found</h4>
              {filters.size > 0 ? (
                <small>
                  There are no requests matching your selected filter(s).
                </small>
              ) : (
                <small>
                  Looks like there are no airlock requests yet. Create a new
                  request to get started.
                </small>
              )}
            </div>
          )}
      </div>

      <Routes>
        <Route
          path="new"
          element={<AirlockNewRequest onCreateRequest={handleNewRequest} />}
        />
        <Route
          path=":requestId"
          element={
            <AirlockViewRequest
              requests={airlockRequests}
              onUpdateRequest={getAirlockRequests}
            />
          }
        />
      </Routes>
    </>
  );
};
