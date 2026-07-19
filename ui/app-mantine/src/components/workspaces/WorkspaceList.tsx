import React, { useCallback, useContext, useEffect, useState } from "react";
import {
  ActionIcon,
  Box,
  Button,
  Group,
  Menu,
  TextInput,
} from "@mantine/core";
import {
  IconArrowsSort,
  IconSearch,
  IconSortAscending,
  IconSortDescending,
  IconX,
} from "@tabler/icons-react";
import { Workspace } from "../../models/workspace";
import { ResourceCardList } from "../shared/ResourceCardList";
import { Resource } from "../../models/resource";
import { CostsContext } from "../../contexts/CostsContext";
interface WorkspaceListProps {
  workspaces: Array<Workspace>;
  updateWorkspace: (w: Workspace) => void;
  removeWorkspace: (w: Workspace) => void;
  addWorkspace: (w: Workspace) => void;
}

type SortOption = "name" | "id" | "created" | "cost";

export const WorkspaceList: React.FunctionComponent<WorkspaceListProps> = ({
  workspaces,
  updateWorkspace,
  removeWorkspace,
  addWorkspace,
}) => {
  // State for sorting and filtering
  const [sortBy, setSortBy] = useState<SortOption>("name");
  const [sortAscending, setSortAscending] = useState(true);
  const [searchFilter, setSearchFilter] = useState("");
  const [filteredWorkspaces, setFilteredWorkspaces] = useState<Workspace[]>([]);

  const costsCtx = useContext(CostsContext);

  // Load sort preferences from localStorage on mount
  useEffect(() => {
    const savedSortBy = localStorage.getItem("workspace-sort-by") as SortOption;
    const savedSortAscending = localStorage.getItem("workspace-sort-ascending");

    if (savedSortBy) {
      setSortBy(savedSortBy);
    }
    if (savedSortAscending) {
      setSortAscending(savedSortAscending === "true");
    }
  }, []);

  // Save sort preferences to localStorage
  useEffect(() => {
    localStorage.setItem("workspace-sort-by", sortBy);
    localStorage.setItem("workspace-sort-ascending", sortAscending.toString());
  }, [sortBy, sortAscending]);

  // Get workspace cost by ID
  const getWorkspaceCost = useCallback(
    (workspaceId: string): number => {
      const workspaceCost = costsCtx.costs.find((cost) => cost.id === workspaceId);
      if (workspaceCost && workspaceCost.costs.length > 0) {
        // Return the latest cost (assume sorted by date)
        return workspaceCost.costs[workspaceCost.costs.length - 1].cost;
      }
      return 0;
    },
    [costsCtx.costs],
  );

  // Sort workspaces based on current sort criteria
  const sortWorkspaces = useCallback(
    (workspacesToSort: Workspace[]): Workspace[] => {
      const sorted = [...workspacesToSort].sort((a, b) => {
        let comparison = 0;

        switch (sortBy) {
          case "name":
            comparison = (a.properties?.display_name || a.id).localeCompare(
              b.properties?.display_name || b.id,
            );
            break;
          case "id":
            comparison = a.id.localeCompare(b.id);
            break;
          case "created":
            comparison = a.updatedWhen - b.updatedWhen;
            break;
          case "cost":
            comparison = getWorkspaceCost(a.id) - getWorkspaceCost(b.id);
            break;
          default:
            comparison = 0;
        }

        return sortAscending ? comparison : -comparison;
      });

      return sorted;
    },
    [sortBy, sortAscending, getWorkspaceCost],
  );

  // Filter workspaces based on search criteria
  const filterWorkspaces = useCallback(
    (workspacesToFilter: Workspace[]): Workspace[] => {
      if (!searchFilter.trim()) {
        return workspacesToFilter;
      }

      const searchTerm = searchFilter.toLowerCase();
      return workspacesToFilter.filter((workspace) => {
        const displayName = workspace.properties?.display_name?.toLowerCase() || "";
        const workspaceId = workspace.id.toLowerCase();
        return displayName.includes(searchTerm) || workspaceId.includes(searchTerm);
      });
    },
    [searchFilter],
  );

  // Apply filtering and sorting whenever workspaces or criteria change
  useEffect(() => {
    const filtered = filterWorkspaces(workspaces);
    const sorted = sortWorkspaces(filtered);
    setFilteredWorkspaces(sorted);
  }, [workspaces, filterWorkspaces, sortWorkspaces]);

  // Handle sort change
  const handleSortChange = (newSortBy: SortOption) => {
    if (newSortBy === sortBy) {
      setSortAscending(!sortAscending);
    } else {
      setSortBy(newSortBy);
      setSortAscending(true);
    }
  };

  // Icon reflecting current sort state for a given option
  const sortIconFor = (option: SortOption) =>
    sortBy === option
      ? sortAscending
        ? IconSortAscending
        : IconSortDescending
      : IconArrowsSort;

  // Sort menu item definitions
  const sortMenuItems: { key: SortOption; text: string }[] = [
    { key: "name", text: "Workspace Name" },
    { key: "id", text: "Workspace ID" },
    { key: "created", text: "Creation Date" },
    { key: "cost", text: "Workspace Cost" },
  ];

  const getSortDisplayText = () => {
    const sortLabels: Record<string, string> = {
      name: "Workspace Name",
      id: "Workspace ID",
      created: "Creation Date",
      cost: "Workspace Cost",
    };
    const sortLabel = sortLabels[sortBy] || "Unknown Sort";
    const direction = sortAscending ? "↑" : "↓";
    return `Sort: ${sortLabel} ${direction}`;
  };

  return (
    <>
      <Box>
        <Group justify="space-between" mb="sm" wrap="wrap" aria-label="Workspace list controls">
          <TextInput
            placeholder="Search workspaces by name or ID..."
            value={searchFilter}
            onChange={(e) => setSearchFilter(e.currentTarget.value)}
            leftSection={<IconSearch size={16} />}
            rightSection={
              searchFilter ? (
                <ActionIcon
                  variant="subtle"
                  aria-label="Clear search"
                  onClick={() => setSearchFilter("")}
                >
                  <IconX size={16} />
                </ActionIcon>
              ) : undefined
            }
            w={300}
          />
          <Group gap="xs">
            <Menu shadow="md" position="bottom-end">
              <Menu.Target>
                <Button variant="default" leftSection={<IconArrowsSort size={16} />}>
                  {getSortDisplayText()}
                </Button>
              </Menu.Target>
              <Menu.Dropdown>
                {sortMenuItems.map((item) => {
                  const Icon = sortIconFor(item.key);
                  return (
                    <Menu.Item
                      key={item.key}
                      leftSection={<Icon size={16} />}
                      onClick={() => handleSortChange(item.key)}
                    >
                      {item.text}
                    </Menu.Item>
                  );
                })}
              </Menu.Dropdown>
            </Menu>
            <Button
              variant="subtle"
              leftSection={<IconX size={16} />}
              disabled={!searchFilter.trim()}
              onClick={() => setSearchFilter("")}
            >
              Clear search
            </Button>
          </Group>
        </Group>
        <ResourceCardList
          resources={filteredWorkspaces}
          updateResource={(r: Resource) => updateWorkspace(r as Workspace)}
          removeResource={(r: Resource) => removeWorkspace(r as Workspace)}
          emptyText={
            searchFilter
              ? `No workspaces found matching "${searchFilter}". Try a different search term.`
              : "No workspaces to display. Create one to get started."
          }
        />
      </Box>
    </>
  );
};
