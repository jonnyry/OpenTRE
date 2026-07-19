import { Anchor, Box, Group } from "@mantine/core";
import React from "react";
import { ErrorPanel } from "./ErrorPanel";

interface ResourceOperationListItemProps {
  header: string;
  val: string;
  isError?: boolean;
}

export const ResourceOperationListItem: React.FunctionComponent<
  ResourceOperationListItemProps
> = (props: ResourceOperationListItemProps) => {
  const [isErrorPanelOpen, setIsErrorPanelOpen] = React.useState(false);

  return (
    <>
      <Group wrap="wrap" gap={0}>
        <Box c="dimmed" style={{ padding: "5px 0", width: "20%" }}>
          {props.header}
        </Box>

        {props.isError ? (
          <>
            <Box c="dimmed" style={{ padding: "5px 0", width: "80%" }}>
              <Anchor onClick={() => setIsErrorPanelOpen(true)}>
                An error occurred; click to view the error details
              </Anchor>
            </Box>
            <ErrorPanel
              errorMessage={props.val}
              isOpen={isErrorPanelOpen}
              onDismiss={() => setIsErrorPanelOpen(false)}
            />
          </>
        ) : (
          <Box c="dimmed" style={{ padding: "5px 0", width: "80%" }}>
            {props.val}
          </Box>
        )}
      </Group>
    </>
  );
};
