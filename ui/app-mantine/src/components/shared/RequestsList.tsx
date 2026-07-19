import React, { useCallback, useEffect, useMemo, useState } from "react";
import {
  ActionIcon,
  Avatar,
  Button,
  Group,
  Menu,
  Skeleton,
  Stack,
  Table,
  Text,
  TextInput,
} from "@mantine/core";
import {
  IconArrowsSort,
  IconCheck,
  IconChevronDown,
  IconFile,
  IconFileDescription,
  IconFilter,
  IconFolder,
  IconRefresh,
  IconSearch,
  IconSortAscending,
  IconSortDescending,
  IconX,
} from "@tabler/icons-react";
import { HttpMethod, useAuthApiCall } from "../../hooks/useAuthApiCall";
import { ApiEndpoint } from "../../models/apiEndpoints";
import {
  AirlockRequest,
  AirlockRequestStatus,
  AirlockRequestType,
} from "../../models/airlock";
import moment from "moment";
import { useNavigate } from "react-router-dom";
import { LoadingState } from "../../models/loadingState";
import { APIError } from "../../models/exceptions";
import { ExceptionLayout } from "./ExceptionLayout";

interface Workspace {
  id: string;
  properties: {
    display_name: string;
  };
}

const initials = (name?: string) =>
  (name || "")
    .split(" ")
    .map((n) => n[0])
    .slice(0, 2)
    .join("");

// A sortable, optionally filterable, table column header.
interface HeaderMenuProps {
  label: string;
  sortKey: string;
  orderBy: string;
  orderAscending: boolean;
  onSort: (key: string) => void;
  filterOptions?: string[];
  filters: Map<string, string>;
  onFilterChange: (key: string, value: string) => void;
}

const SortableHeader: React.FunctionComponent<HeaderMenuProps> = ({
  label,
  sortKey,
  orderBy,
  orderAscending,
  onSort,
  filterOptions,
  filters,
  onFilterChange,
}) => {
  const sortIcon =
    orderBy === sortKey ? (
      orderAscending ? (
        <IconSortAscending size={14} />
      ) : (
        <IconSortDescending size={14} />
      )
    ) : null;

  if (!filterOptions) {
    return (
      <Table.Th
        onClick={() => onSort(sortKey)}
        style={{ cursor: "pointer", whiteSpace: "nowrap" }}
      >
        <Group gap={4} wrap="nowrap">
          <span>{label}</span>
          {sortIcon}
        </Group>
      </Table.Th>
    );
  }

  return (
    <Table.Th style={{ whiteSpace: "nowrap" }}>
      <Menu shadow="md" position="bottom-start" withinPortal>
        <Menu.Target>
          <Group gap={4} wrap="nowrap" style={{ cursor: "pointer" }}>
            <span>{label}</span>
            {sortIcon}
            {filters.has(sortKey) && <IconFilter size={14} />}
          </Group>
        </Menu.Target>
        <Menu.Dropdown>
          <Menu.Item
            leftSection={<IconArrowsSort size={16} />}
            onClick={() => onSort(sortKey)}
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
              {filterOptions.map((option) => (
                <Menu.Item
                  key={option}
                  leftSection={
                    filters.get(sortKey) === option ? (
                      <IconCheck size={16} />
                    ) : (
                      <span style={{ display: "inline-block", width: 16 }} />
                    )
                  }
                  onClick={() => onFilterChange(sortKey, option)}
                >
                  {option}
                </Menu.Item>
              ))}
            </Menu.Dropdown>
          </Menu>
        </Menu.Dropdown>
      </Menu>
    </Table.Th>
  );
};

export const RequestsList: React.FunctionComponent = () => {
  const [myAirlockRequests, setMyAirlockRequests] = useState(
    [] as AirlockRequest[],
  );
  const [airlockManagerRequests, setAirlockManagerRequests] = useState(
    [] as AirlockRequest[],
  );
  const [airlockRequests, setAirlockRequests] = useState(
    [] as AirlockRequest[],
  );
  const [orderBy, setOrderBy] = useState("updatedWhen");
  const [orderAscending, setOrderAscending] = useState(false);
  const [filters, setFilters] = useState(new Map<string, string>());
  const [loadingState, setLoadingState] = useState(LoadingState.Loading);
  const [apiError, setApiError] = useState<APIError>();
  const [activeFilter, setActiveFilter] = useState<string>("myRequests");
  const [searchText, setSearchText] = useState("");
  const apiCall = useAuthApiCall();
  const navigate = useNavigate();

  const mapRequestsToWorkspace = (
    requests: AirlockRequest[],
    workspaces: Workspace[],
  ) => {
    return requests.map((request) => {
      const workspace = workspaces.find((w) => w.id === request.workspaceId);
      return {
        ...request,
        workspace: workspace
          ? workspace.properties.display_name
          : "Unknown Workspace",
      };
    });
  };

  const buildQuery = useCallback(() => {
    const params = new URLSearchParams();
    filters.forEach((value, key) => {
      params.append(key, value);
    });
    if (orderBy) {
      params.append("order_by", orderBy);
      params.append("order_ascending", String(orderAscending));
    }
    const query = params.toString();
    return query ? `?${query}` : "";
  }, [filters, orderBy, orderAscending]);

  const updateDisplayedRequests = useCallback(() => {
    if (activeFilter === "allRequests") {
      setAirlockRequests(airlockManagerRequests);
    } else if (activeFilter === "awaitingMyReview") {
      setAirlockRequests(
        airlockManagerRequests.filter(
          (r) => r.status === AirlockRequestStatus.InReview,
        ),
      );
    } else {
      setAirlockRequests(myAirlockRequests);
    }
  }, [activeFilter, airlockManagerRequests, myAirlockRequests]);

  const getAirlockRequests = useCallback(async () => {
    setApiError(undefined);
    setLoadingState(LoadingState.Loading);
    try {
      const query = buildQuery();
      const workspacePromise = apiCall(ApiEndpoint.Workspaces, HttpMethod.Get);
      const myRequestsPromise = apiCall(
        `${ApiEndpoint.Requests}${query}`,
        HttpMethod.Get,
      );
      const managerRequestsPromise = apiCall(
        `${ApiEndpoint.Requests}${query}${query ? "&" : "?"}airlock_manager=true`,
        HttpMethod.Get,
      );

      const [{ workspaces: fetchedWorkspaces }, myRequests, managerRequests] =
        await Promise.all([
          workspacePromise,
          myRequestsPromise,
          managerRequestsPromise,
        ]);

      const mappedMyRequests = mapRequestsToWorkspace(
        myRequests,
        fetchedWorkspaces || [],
      );
      const mappedManagerRequests = mapRequestsToWorkspace(
        managerRequests,
        fetchedWorkspaces || [],
      );

      setMyAirlockRequests(mappedMyRequests);
      setAirlockManagerRequests(mappedManagerRequests);
      setLoadingState(LoadingState.Ok);
    } catch (err: any) {
      err.userMessage = "Error fetching airlock requests";
      setApiError(err);
      setLoadingState(LoadingState.Error);
    }
  }, [apiCall, buildQuery]);

  useEffect(() => {
    getAirlockRequests();
  }, [getAirlockRequests]);

  useEffect(() => {
    updateDisplayedRequests();
  }, [updateDisplayedRequests]);

  const orderRequests = (key: string) => {
    setOrderBy((o) => {
      if (o === key) {
        setOrderAscending((previous) => !previous);
        return key;
      }
      return key;
    });
  };

  const handleSortChange = (field: string) => {
    setOrderBy((current) => {
      if (current === field) {
        setOrderAscending((prev) => !prev);
        return current;
      }
      setOrderAscending(false);
      return field;
    });
  };

  const onFilterChange = (key: string, option: string) => {
    setFilters((f) => {
      const next = new Map(f);
      if (next.get(key) === option) {
        next.delete(key);
      } else {
        next.set(key, option);
      }
      return next;
    });
  };

  const sortOptions: { key: string; label: string }[] = [
    { key: "updatedWhen", label: "Last Updated" },
    { key: "createdWhen", label: "Created Date" },
    { key: "title", label: "Title" },
    { key: "status", label: "Status" },
  ];

  const getSortDisplayText = () => {
    const option = sortOptions.find((opt) => opt.key === orderBy);
    if (!option) {
      return "Sort: Last Updated";
    }
    return `Sort: ${option.label} ${orderAscending ? "↑" : "↓"}`;
  };

  const quickFilters: { key: string; text: string; onClick: () => void }[] =
    [];

  quickFilters.push({
    key: "myRequests",
    text: "My Requests",
    onClick: () => {
      setActiveFilter("myRequests");
      if (filters.size > 0) {
        setFilters(new Map());
      }
      setAirlockRequests(myAirlockRequests);
    },
  });

  if (airlockManagerRequests.length > 0) {
    quickFilters.push({
      key: "awaitingMyReview",
      text: "Awaiting my review",
      onClick: () => {
        setActiveFilter("awaitingMyReview");
        if (filters.size > 0) {
          setFilters(new Map());
        }
        setAirlockRequests(
          airlockManagerRequests.filter(
            (r) => r.status === AirlockRequestStatus.InReview,
          ),
        );
      },
    });

    quickFilters.push({
      key: "allRequests",
      text: "All Requests",
      onClick: () => {
        setActiveFilter("allRequests");
        if (filters.size > 0) {
          setFilters(new Map());
        }
        setAirlockRequests(airlockManagerRequests);
      },
    });
  }

  const filteredRequests = useMemo(() => {
    const term = searchText.trim().toLowerCase();
    if (!term) {
      return airlockRequests;
    }
    return airlockRequests.filter((request) => {
      const candidates = [
        request.workspaceId,
        request.title,
        request.createdBy?.name,
        request.createdBy?.email,
        request.status,
        request.type,
      ]
        .filter(Boolean)
        .map((value) => value!.toString().toLowerCase());
      return candidates.some((value) => value.includes(term));
    });
  }, [airlockRequests, searchText]);

  const renderRequestIcon = (request: AirlockRequest) => {
    if (request.status === AirlockRequestStatus.Draft) {
      return <IconFolder size={16} />;
    } else if (request.files?.length > 0 && request.files[0].name) {
      return <IconFile size={16} />;
    }
    return <IconFileDescription size={16} />;
  };

  return (
    <>
      <Stack className="tre-panel" gap="sm">
        <Group justify="space-between" align="center">
          <h1 style={{ marginBottom: 0 }}>Airlock Requests</h1>
          <Button
            variant="subtle"
            leftSection={<IconRefresh size={16} />}
            onClick={() => getAirlockRequests()}
          >
            Refresh
          </Button>
        </Group>
        <Group gap="xs">
          {quickFilters.map((f) => (
            <Button
              key={f.key}
              size="xs"
              variant={activeFilter === f.key ? "filled" : "subtle"}
              onClick={f.onClick}
            >
              {f.text}
            </Button>
          ))}
        </Group>
        <Group justify="space-between" align="center">
          <TextInput
            placeholder="Search requests..."
            value={searchText}
            onChange={(e) => setSearchText(e.currentTarget.value)}
            leftSection={<IconSearch size={16} />}
            rightSection={
              searchText.trim().length > 0 ? (
                <ActionIcon
                  variant="subtle"
                  aria-label="Clear search"
                  onClick={() => setSearchText("")}
                >
                  <IconX size={14} />
                </ActionIcon>
              ) : undefined
            }
            w={320}
          />
          <Menu shadow="md" position="bottom-end" withinPortal>
            <Menu.Target>
              <Button variant="default" rightSection={<IconChevronDown size={14} />}>
                {getSortDisplayText()}
              </Button>
            </Menu.Target>
            <Menu.Dropdown>
              {sortOptions.map((option) => (
                <Menu.Item
                  key={option.key}
                  leftSection={
                    orderBy === option.key ? (
                      orderAscending ? (
                        <IconSortAscending size={16} />
                      ) : (
                        <IconSortDescending size={16} />
                      )
                    ) : (
                      <IconArrowsSort size={16} />
                    )
                  }
                  onClick={() => handleSortChange(option.key)}
                >
                  {option.label}
                </Menu.Item>
              ))}
            </Menu.Dropdown>
          </Menu>
        </Group>
      </Stack>
      {apiError && <ExceptionLayout e={apiError} />}
      <div className="tre-resource-panel" style={{ padding: "0px" }}>
        <Table verticalSpacing="sm" highlightOnHover className="tre-table">
          <Table.Thead>
            <Table.Tr>
              <Table.Th style={{ width: 30 }}></Table.Th>
              <Table.Th>Workspace</Table.Th>
              <Table.Th>Title</Table.Th>
              <Table.Th>Creator</Table.Th>
              <SortableHeader
                label="Type"
                sortKey="type"
                orderBy={orderBy}
                orderAscending={orderAscending}
                onSort={orderRequests}
                filterOptions={Object.values(AirlockRequestType)}
                filters={filters}
                onFilterChange={onFilterChange}
              />
              <SortableHeader
                label="Status"
                sortKey="status"
                orderBy={orderBy}
                orderAscending={orderAscending}
                onSort={orderRequests}
                filterOptions={Object.values(AirlockRequestStatus)}
                filters={filters}
                onFilterChange={onFilterChange}
              />
              <SortableHeader
                label="Created"
                sortKey="createdTime"
                orderBy={orderBy}
                orderAscending={orderAscending}
                onSort={orderRequests}
                filters={filters}
                onFilterChange={onFilterChange}
              />
              <SortableHeader
                label="Updated"
                sortKey="updatedWhen"
                orderBy={orderBy}
                orderAscending={orderAscending}
                onSort={orderRequests}
                filters={filters}
                onFilterChange={onFilterChange}
              />
            </Table.Tr>
          </Table.Thead>
          <Table.Tbody>
            {loadingState === LoadingState.Loading &&
              Array.from({ length: 5 }).map((_, i) => (
                <Table.Tr key={i}>
                  {Array.from({ length: 8 }).map((__, j) => (
                    <Table.Td key={j}>
                      <Skeleton height={16} />
                    </Table.Td>
                  ))}
                </Table.Tr>
              ))}
            {loadingState !== LoadingState.Loading &&
              filteredRequests.map((request: any) => (
                <Table.Tr
                  key={request.id}
                  onClick={() =>
                    navigate(
                      `/${ApiEndpoint.Workspaces}/${request.workspaceId}/${ApiEndpoint.AirlockRequests}/${request.id}`,
                    )
                  }
                  style={{ cursor: "pointer" }}
                >
                  <Table.Td>{renderRequestIcon(request)}</Table.Td>
                  <Table.Td>{request.workspace}</Table.Td>
                  <Table.Td>{request.title}</Table.Td>
                  <Table.Td>
                    <Group gap="xs" wrap="nowrap">
                      <Avatar radius="xl" size="sm">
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
        {filteredRequests.length === 0 &&
          loadingState !== LoadingState.Loading && (
            <div
              style={{ textAlign: "center", padding: "50px 10px 100px 10px" }}
            >
              <h4>No requests found</h4>
              {filters.size > 0 || searchText.trim().length > 0 ? (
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
    </>
  );
};
