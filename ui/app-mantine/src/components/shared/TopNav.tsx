import React from "react";
import { Group } from "@mantine/core";
import { IconFlask2Filled } from "@tabler/icons-react";
import { Link } from "react-router-dom";
import { UserMenu } from "./UserMenu";
import { NotificationPanel } from "./notifications/NotificationPanel";
import config from "../../config.json";

export const TopNav: React.FunctionComponent = () => {
  return (
    <Group
      justify="space-between"
      wrap="nowrap"
      px="md"
      h={50}
      bg="brand.8"
      c="white"
    >
      <Link to="/" className="tre-home-link">
        <IconFlask2Filled
          size={22}
          style={{ marginRight: 10, verticalAlign: "middle" }}
        />
        <h5 style={{ display: "inline", margin: 0 }}>
          {(config.uiSiteName ?? "") === "" ? "Open TRE" : config.uiSiteName}
        </h5>
      </Link>
      <Group wrap="nowrap" gap="sm">
        <NotificationPanel />
        <UserMenu />
      </Group>
    </Group>
  );
};
