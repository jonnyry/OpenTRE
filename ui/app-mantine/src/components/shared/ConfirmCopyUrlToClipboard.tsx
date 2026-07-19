import { ActionIcon, Group, Modal, Text, TextInput, Tooltip } from "@mantine/core";
import { IconCopy } from "@tabler/icons-react";
import React, { useState } from "react";
import { Resource } from "../../models/resource";

interface ConfirmCopyUrlToClipboardProps {
  resource: Resource;
  onDismiss: () => void;
}

// show a explanation about why connect is disabled, and show a copy to clipboard tool tip
export const ConfirmCopyUrlToClipboard: React.FunctionComponent<
  ConfirmCopyUrlToClipboardProps
> = (props: ConfirmCopyUrlToClipboardProps) => {
  const COPY_TOOL_TIP_DEFAULT_MESSAGE = "Copy to clipboard";

  const [copyToolTipMessage, setCopyToolTipMessage] = useState<string>(
    COPY_TOOL_TIP_DEFAULT_MESSAGE,
  );

  const handleCopyUrl = () => {
    navigator.clipboard.writeText(props.resource.properties.connection_uri);
    setCopyToolTipMessage("Copied");
    setTimeout(
      () => setCopyToolTipMessage(COPY_TOOL_TIP_DEFAULT_MESSAGE),
      3000,
    );
  };

  return (
    <Modal
      opened={true}
      onClose={() => props.onDismiss()}
      title="Access a Protected Endpoint"
      size={450}
    >
      <Text size="sm" mb="sm">
        Copy the link below, paste it and use it from a workspace virtual
        machine
      </Text>
      <Group align="center" gap="xs" wrap="nowrap">
        <TextInput
          readOnly
          value={props.resource.properties.connection_uri}
          style={{ flexGrow: 1 }}
        />
        <Tooltip label={copyToolTipMessage}>
          <ActionIcon
            variant="filled"
            size="lg"
            onClick={() => {
              handleCopyUrl();
            }}
            aria-label="Copy to clipboard"
          >
            <IconCopy size={18} />
          </ActionIcon>
        </Tooltip>
      </Group>
    </Modal>
  );
};
