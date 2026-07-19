import { Group, Text } from "@mantine/core";
import moment from "moment";
import React from "react";
import { Resource } from "../../models/resource";
import { ComplexPropertyModal } from "./ComplexItemDisplay";

interface ResourcePropertyPanelProps {
  resource: Resource;
}

interface ResourcePropertyPanelItemProps {
  header: string;
  val: any;
}

export const ResourcePropertyPanelItem: React.FunctionComponent<
  ResourcePropertyPanelItemProps
> = (props: ResourcePropertyPanelItemProps) => {
  const itemStyle: React.CSSProperties = {
    padding: 5,
    width: 150,
    wordBreak: "break-all",
  };

  function renderValue(val: any, title: string) {
    if (typeof val === "string") {
      if (val && val.startsWith("https://")) {
        return (
          <a href={val.toString()} target="_blank" rel="noreferrer">
            {val}
          </a>
        );
      }
      return val;
    }

    if (typeof val === "object")
      return <ComplexPropertyModal val={val} title={title} />;

    return val.toString();
  }

  return (
    <Group wrap="wrap" gap={0} align="flex-start">
      <Text c="dimmed" size="sm" style={{ ...itemStyle, flexGrow: 1 }}>
        {props.header}
      </Text>
      <Text c="dimmed" size="sm" style={{ ...itemStyle, flexGrow: 3 }}>
        : {renderValue(props.val, props.header)}
      </Text>
    </Group>
  );
};

export const ResourcePropertyPanel: React.FunctionComponent<
  ResourcePropertyPanelProps
> = (props: ResourcePropertyPanelProps) => {
  const columnStyle: React.CSSProperties = {
    padding: 0,
    minWidth: 300,
    flexGrow: 1,
  };

  function userFriendlyKey(key: String) {
    let friendlyKey = key.replaceAll("_", " ");
    return (
      friendlyKey.charAt(0).toUpperCase() + friendlyKey.slice(1).toLowerCase()
    );
  }

  return props.resource && props.resource.id ? (
    <Group wrap="wrap" align="flex-start">
      <div style={columnStyle}>
        <ResourcePropertyPanelItem
          header={"Resource ID"}
          val={props.resource.id}
        />
        <ResourcePropertyPanelItem
          header={"Resource type"}
          val={props.resource.resourceType}
        />
        <ResourcePropertyPanelItem
          header={"Resource path"}
          val={props.resource.resourcePath}
        />
        <ResourcePropertyPanelItem
          header={"Template name"}
          val={props.resource.templateName}
        />
        <ResourcePropertyPanelItem
          header={"Template version"}
          val={props.resource.templateVersion}
        />
        <ResourcePropertyPanelItem
          header={"Is enabled"}
          val={props.resource.isEnabled.toString()}
        />
        <ResourcePropertyPanelItem header={"User"} val={props.resource.user.name} />
        <ResourcePropertyPanelItem
          header={"Last updated"}
          val={moment
            .unix(props.resource.updatedWhen)
            .toDate()
            .toDateString()}
        />
      </div>
      <div style={columnStyle}>
        {Object.keys(props.resource.properties).map((key) => {
          let val = (props.resource.properties as any)[key];
          return (
            <ResourcePropertyPanelItem
              header={userFriendlyKey(key)}
              val={val}
              key={key}
            />
          );
        })}
      </div>
    </Group>
  ) : (
    <></>
  );
};
