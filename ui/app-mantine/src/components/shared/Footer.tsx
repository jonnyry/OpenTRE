import React, { useEffect, useState } from "react";
import { ActionIcon, Group, Popover, Stack, Text } from "@mantine/core";
import { IconInfoCircle } from "@tabler/icons-react";
import { HttpMethod, useAuthApiCall } from "../../hooks/useAuthApiCall";
import { ApiEndpoint } from "../../models/apiEndpoints";
import config from "../../config.json";

// TODO:
// - change text to link
// - include any small print

interface ApiMetadata {
  api_version?: string;
}

interface UIConfig {
  version?: string;
  uiFooterText?: string;
}

export const Footer: React.FunctionComponent = () => {
  const [showInfo, setShowInfo] = useState(false);
  const [apiMetadata, setApiMetadata] = useState<ApiMetadata>();
  const [health, setHealth] = useState<{
    services: [{ service: string; status: string }];
  }>();
  const apiCall = useAuthApiCall();

  useEffect(() => {
    const getMeta = async () => {
      const result = await apiCall(ApiEndpoint.Metadata, HttpMethod.Get);
      setApiMetadata(result);
    };
    const getHealth = async () => {
      const result = await apiCall(ApiEndpoint.Health, HttpMethod.Get);
      setHealth(result);
    };
    getMeta();
    getHealth();
  }, [apiCall]);

  const uiConfig = config as UIConfig;

  return (
    <Group
      justify="space-between"
      align="center"
      bg="brand.8"
      c="white"
      px="md"
      style={{ lineHeight: "25px" }}
    >
      <Text c="white">
        {(uiConfig.uiFooterText ?? "") === ""
          ? "Open Trusted Research Environment"
          : uiConfig.uiFooterText}
      </Text>
      <Popover
        opened={showInfo}
        onChange={setShowInfo}
        width={250}
        withArrow
        position="top-end"
      >
        <Popover.Target>
          <ActionIcon
            variant="subtle"
            c="white"
            id="info"
            onClick={() => setShowInfo(!showInfo)}
          >
            <IconInfoCircle size={18} />
          </ActionIcon>
        </Popover.Target>
        <Popover.Dropdown>
          <Text fw={600} size="lg" mb={12}>
            Open TRE
          </Text>
          <Stack gap={5}>
            {uiConfig.version && (
              <Group justify="space-between">
                <Text size="sm">UI Version:</Text>
                <Text size="sm">{uiConfig.version}</Text>
              </Group>
            )}
            {apiMetadata?.api_version && (
              <Group justify="space-between">
                <Text size="sm">API Version:</Text>
                <Text size="sm">{apiMetadata.api_version}</Text>
              </Group>
            )}
          </Stack>
          <Stack gap={5} mt={10} pt={8} style={{ borderTop: "1px solid #e8e8e8" }}>
            {health?.services?.map((s) => (
              <Group justify="space-between" key={s.service}>
                <Text size="sm">{s.service}:</Text>
                <Text size="sm">{s.status}</Text>
              </Group>
            ))}
          </Stack>
        </Popover.Dropdown>
      </Popover>
    </Group>
  );
};
