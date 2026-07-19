import React from "react";
import { Group, Text } from "@mantine/core";
import { VMPowerStates } from "../../models/resource";

interface PowerStateBadgeProps {
  state: VMPowerStates;
}

export const PowerStateBadge: React.FunctionComponent<PowerStateBadgeProps> = (
  props: PowerStateBadgeProps,
) => {
  const isRunning = props.state === VMPowerStates.Running;

  return (
    <>
      {props.state && (
        <Group gap={5} wrap="nowrap" c="dimmed" m={6}>
          <span
            style={{
              height: 8,
              width: 8,
              borderRadius: "50%",
              display: "inline-block",
              backgroundColor: isRunning ? "var(--mantine-color-teal-7)" : "var(--mantine-color-red-7)",
            }}
          />
          <Text size="xs">{props.state.replace("VM ", "")}</Text>
        </Group>
      )}
    </>
  );
};
