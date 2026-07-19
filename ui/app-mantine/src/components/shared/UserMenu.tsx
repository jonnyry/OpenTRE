import React from "react";
import { Avatar, Group, Menu, Text, UnstyledButton } from "@mantine/core";
import { IconLogout } from "@tabler/icons-react";
import { useAccount, useMsal } from "@azure/msal-react";

export const UserMenu: React.FunctionComponent = () => {
  const { instance, accounts } = useMsal();
  const account = useAccount(accounts[0] || {});

  return (
    <Menu shadow="md" position="bottom-end" withArrow>
      <Menu.Target>
        <UnstyledButton className="tre-user-menu">
          <Group gap="xs" wrap="nowrap">
            <Avatar color="white" radius="xl" size={32}>
              {account?.name
                ? account.name
                    .split(" ")
                    .map((n) => n[0])
                    .slice(0, 2)
                    .join("")
                : "?"}
            </Avatar>
            <Text c="white" size="sm" visibleFrom="sm">
              {account?.name}
            </Text>
          </Group>
        </UnstyledButton>
      </Menu.Target>
      <Menu.Dropdown>
        <Menu.Item
          leftSection={<IconLogout size={16} />}
          onClick={() => instance.logout()}
        >
          Logout
        </Menu.Item>
      </Menu.Dropdown>
    </Menu>
  );
};
