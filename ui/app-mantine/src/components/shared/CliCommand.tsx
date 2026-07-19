import { Box, Loader, Stack, Text, Tooltip, ActionIcon } from "@mantine/core";
import { IconCopy } from "@tabler/icons-react";
import React, { useState } from "react";

interface CliCommandProps {
  command: string;
  title: string;
  isLoading: boolean;
}

export const CliCommand: React.FunctionComponent<CliCommandProps> = (
  props: CliCommandProps,
) => {
  const COPY_TOOL_TIP_DEFAULT_MESSAGE = "Copy to clipboard";
  const [copyToolTipMessage, setCopyToolTipMessage] = useState<string>(
    COPY_TOOL_TIP_DEFAULT_MESSAGE,
  );

  const handleCopyCommand = () => {
    navigator.clipboard.writeText(props.command);
    setCopyToolTipMessage("Copied");
    setTimeout(
      () => setCopyToolTipMessage(COPY_TOOL_TIP_DEFAULT_MESSAGE),
      3000,
    );
  };

  const renderCommand = () => {
    // regex to match only the command part (without the parameters)
    const commandMatches = props.command.match(/^((?! -).)*/);

    if (!commandMatches) {
      return;
    }

    const commandWithoutParams = commandMatches[0];
    const paramsOnly = props.command.replace(commandWithoutParams, "");
    // regex to match all the parameters, along with their assigned values
    const paramsList = paramsOnly.match(
      /(?<= )-{1,2}[\w-]+(?:(?!( -){1,2}).)*/g,
    );

    return (
      <Box
        style={{
          padding: "15px",
          backgroundColor: "#f2f2f2",
          border: "1px solid #e6e6e6",
        }}
      >
        <code style={{ color: "blue", fontSize: "13px" }}>
          {commandWithoutParams}
        </code>
        <Box style={{ paddingLeft: "30px" }}>
          {paramsList?.map((paramWithValue, index) => {
            // split the parameter from it's value
            const splitParam = paramWithValue.split(/\s(.*)/);

            const param = splitParam[0];
            const paramValue = ` ${splitParam[1] || ""}`;
            const paramValueIsComment = paramValue?.match(/<.*?>/);

            return (
              <div key={`${param}-${index}`} style={{ wordBreak: "break-all", fontSize: "13px" }}>
                <code style={{ color: "teal" }}>{param}</code>
                <code
                  style={{ color: paramValueIsComment ? "firebrick" : "black" }}
                >
                  {paramValue}
                </code>
              </div>
            );
          })}
        </Box>
      </Box>
    );
  };

  return (
    <Stack gap={0}>
      <Stack
        style={{
          flexDirection: "row",
          backgroundColor: "#e6e6e6",
          alignItems: "center",
        }}
      >
        <Box style={{ flexGrow: 1, paddingLeft: "10px", height: "100%" }}>
          <Text>{props.title}</Text>
        </Box>
        <Box style={{ alignSelf: "flex-end" }}>
          <Tooltip label={copyToolTipMessage}>
            <ActionIcon
              variant="subtle"
              style={{ minWidth: "40px" }}
              onClick={() => {
                if (props.command) {
                  handleCopyCommand();
                }
              }}
            >
              <IconCopy size={16} />
            </ActionIcon>
          </Tooltip>
        </Box>
      </Stack>
      {!props.isLoading ? (
        renderCommand()
      ) : (
        <Box
          style={{
            padding: "15px",
            backgroundColor: "#f2f2f2",
            border: "1px solid #e6e6e6",
            display: "flex",
            alignItems: "center",
            gap: 8,
          }}
        >
          <Loader size="sm" />
          <Text>Generating command...</Text>
        </Box>
      )}
    </Stack>
  );
};
