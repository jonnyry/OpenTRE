import { ActionIcon, Anchor, Modal } from "@mantine/core";
import { IconChevronDown, IconChevronUp } from "@tabler/icons-react";
import React, { useState } from "react";

interface ComplexPropertyModalProps {
  val: any;
  title: string;
}
export const ComplexPropertyModal: React.FunctionComponent<
  ComplexPropertyModalProps
> = (props: ComplexPropertyModalProps) => {
  const [isOpen, setIsOpen] = useState(false);

  return (
    <>
      <Anchor onClick={() => setIsOpen(true)}>[details]</Anchor>
      <Modal
        opened={isOpen}
        onClose={() => setIsOpen(false)}
        title={props.title}
        closeButtonProps={{ "aria-label": "Close popup modal" }}
      >
        <NestedDisplayItem val={props.val} isExpanded={true} topLayer={true} />
      </Modal>
    </>
  );
};

interface NestedDisplayItemProps {
  val: any;
  isExpanded?: boolean;
  topLayer?: boolean;
}

const NestedDisplayItem: React.FunctionComponent<NestedDisplayItemProps> = (
  props: NestedDisplayItemProps,
) => {
  const [isExpanded, setIsExpanded] = useState(props.isExpanded === true);

  return (
    <>
      {!props.topLayer && (
        <ActionIcon
          variant="subtle"
          onClick={() => setIsExpanded(!isExpanded)}
        >
          {isExpanded ? (
            <IconChevronUp size={16} />
          ) : (
            <IconChevronDown size={16} />
          )}
        </ActionIcon>
      )}
      {isExpanded && (
        <ul className="tre-complex-list">
          {Object.keys(props.val).map((key: string, i) => {
            if (typeof props.val[key] === "object") {
              return (
                <li
                  key={i}
                  className={props.topLayer ? "tre-complex-list-border" : ""}
                >
                  <span style={{ fontSize: "16px" }}>{key}:</span>
                  <NestedDisplayItem val={props.val[key]} isExpanded={false} />
                </li>
              );
            }
            return (
              <li key={i}>
                {isNaN(parseInt(key)) && key + ":"} {props.val[key]}
              </li>
            );
          })}
        </ul>
      )}
    </>
  );
};
