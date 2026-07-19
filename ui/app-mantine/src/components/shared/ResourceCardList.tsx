import React from "react";

import { Group, Text } from "@mantine/core";
import { ResourceCard } from "../shared/ResourceCard";
import { Resource } from "../../models/resource";
import { CachedUser } from "../../models/user";

interface ResourceCardListProps {
  resources: Array<Resource>;
  selectResource?: (resource: Resource) => void;
  updateResource: (resource: Resource) => void;
  removeResource: (resource: Resource) => void;
  emptyText: string;
  readonly?: boolean;
  isExposedExternally?: boolean;
  usersCache?: Map<string, CachedUser>; // ownerId -> user info mapping
}

export const ResourceCardList: React.FunctionComponent<
  ResourceCardListProps
> = (props: ResourceCardListProps) => {
  return (
    <>
      {props.resources.length > 0 ? (
        <Group wrap="wrap" gap={20} style={stackStyles}>
          {props.resources.map((r: Resource, i: number) => {
            return (
              <div key={r.id} style={gridItemStyles}>
                <ResourceCard
                  resource={r}
                  selectResource={(resource: Resource) =>
                    props.selectResource && props.selectResource(resource)
                  }
                  onUpdate={(resource: Resource) =>
                    props.updateResource(resource)
                  }
                  onDelete={(resource: Resource) =>
                    props.removeResource(resource)
                  }
                  itemId={i}
                  readonly={props.readonly}
                  isExposedExternally={
                    r.properties.is_exposed_externally === undefined
                      ? props.isExposedExternally
                      : r.properties.is_exposed_externally
                  }
                  usersCache={props.usersCache}
                />
              </div>
            );
          })}
        </Group>
      ) : (
        <Text size="lg">{props.emptyText}</Text>
      )}
    </>
  );
};

const stackStyles: React.CSSProperties = {
  width: "calc(100% - 20px)",
};

const gridItemStyles: React.CSSProperties = {
  alignItems: "left",
  display: "flex",
  width: 300,
  background: "#f9f9f9",
};
