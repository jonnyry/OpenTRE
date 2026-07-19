import { Box, Group } from "@mantine/core";
import React from "react";

interface ResourceHistoryListItemProps {
  header: string;
  val: string;
}

export const ResourceHistoryListItem: React.FunctionComponent<
  ResourceHistoryListItemProps
> = (props: ResourceHistoryListItemProps) => {
  return (
    <>
      <Group wrap="wrap" gap={0}>
        <Box c="dimmed" style={{ padding: "5px 0", width: "20%" }}>
          {props.header}
        </Box>
        <Box c="dimmed" style={{ padding: "5px 0", width: "80%" }}>
          : {props.val}
        </Box>
      </Group>
    </>
  );
};
