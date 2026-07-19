import { Alert, Anchor, Table } from "@mantine/core";
import { IconChevronDown, IconChevronUp } from "@tabler/icons-react";
import React, { useState } from "react";
import { APIError } from "../../models/exceptions";

interface ExceptionLayoutProps {
  e: APIError;
}

export const ExceptionLayout: React.FunctionComponent<ExceptionLayoutProps> = (
  props: ExceptionLayoutProps,
) => {
  const [showDetails, setShowDetails] = useState(false);
  const [showMessageBar, setShowMessageBar] = useState(true);

  switch (props.e.status) {
    case 403:
      return (
        <Alert color="red" title="Access Denied">
          <h4>{props.e.userMessage}</h4>
          <p>{props.e.message}</p>
          <p>Attempted resource: {props.e.endpoint}</p>
        </Alert>
      );
    case 429:
      return <></>;
    default:
      if (!showMessageBar) return null;
      return (
        showMessageBar && (
          <Alert
            color="red"
            withCloseButton
            onClose={() => setShowMessageBar(false)}
            closeButtonLabel="Close"
          >
            <h3>{props.e.userMessage}</h3>
            <p>{props.e.message}</p>
            <br />

            <Anchor
              title={showDetails ? "Show less" : "Show more"}
              href="#"
              onClick={(e) => {
                e.preventDefault();
                setShowDetails(!showDetails);
              }}
              style={{ position: "relative", top: "2px", paddingLeft: 0 }}
            >
              {showDetails ? (
                <>
                  <IconChevronUp aria-label="Expand Details" size={16} />{" "}
                  {"Hide Details"}
                </>
              ) : (
                <>
                  <IconChevronDown aria-label="Collapse Details" size={16} />{" "}
                  {"Show Details"}{" "}
                </>
              )}
            </Anchor>
            {showDetails && (
              <Table
                withTableBorder
                style={{
                  width: "100%",
                  marginTop: 15,
                }}
              >
                <Table.Tbody>
                  <Table.Tr>
                    <Table.Td>
                      <b>Endpoint</b>
                    </Table.Td>
                    <Table.Td>{props.e.endpoint}</Table.Td>
                  </Table.Tr>
                  <Table.Tr>
                    <Table.Td>
                      <b>Status Code</b>
                    </Table.Td>
                    <Table.Td>{props.e.status || "(none)"}</Table.Td>
                  </Table.Tr>
                  <Table.Tr>
                    <Table.Td>
                      <b>Stack Trace</b>
                    </Table.Td>
                    <Table.Td>{props.e.stack}</Table.Td>
                  </Table.Tr>
                  <Table.Tr>
                    <Table.Td>
                      <b>Exception</b>
                    </Table.Td>
                    <Table.Td>{props.e.exception}</Table.Td>
                  </Table.Tr>
                </Table.Tbody>
              </Table>
            )}
          </Alert>
        )
      );
  }
};
