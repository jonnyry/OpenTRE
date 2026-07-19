import React from "react";
import { Anchor, Box, Group } from "@mantine/core";
import { OperationStep, failedStates } from "../../models/operation";
import { ErrorPanel } from "./ErrorPanel";

interface ResourceOperationStepsListProps {
  header: String;
  val?: OperationStep[];
}

export const ResourceOperationStepsList: React.FunctionComponent<
  ResourceOperationStepsListProps
> = (props: ResourceOperationStepsListProps) => {
  const [openErrorPanelIndex, setOpenErrorPanelIndex] = React.useState<number | null>(null);
  return (
    <Group wrap="wrap" gap={0}>
      <Box c="dimmed" style={{ padding: "5px 0", width: "20%" }}>
        {props.header}
      </Box>
      <div style={{ width: "80%" }}>
        {props.val?.map((step: OperationStep, i: number) => {
          const isError = step.status && failedStates.includes(step.status);
          return (
            <Box c="dimmed" style={{ padding: "5px 0" }} key={i}>
              <div>
                {i + 1}
                {")"} {step.stepTitle}
              </div>
              {isError ? (
                <>
                  <Anchor onClick={() => setOpenErrorPanelIndex(i)}>
                    An error occurred; click to view the error details
                  </Anchor>
                  {openErrorPanelIndex === i && (
                    <ErrorPanel
                      errorMessage={step.message}
                      isOpen={openErrorPanelIndex === i}
                      onDismiss={() => setOpenErrorPanelIndex(null)}
                    />
                  )}
                </>
              ) : (
                <div style={{ color: "var(--mantine-color-gray-6)" }}>
                  {step.message}
                </div>
              )}
            </Box>
          );
        })}
      </div>
    </Group>
  );
};
