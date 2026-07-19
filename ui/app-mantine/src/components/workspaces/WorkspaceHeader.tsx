import { Box } from "@mantine/core";
import { IconCube } from "@tabler/icons-react";
import React, { useContext } from "react";
import { WorkspaceContext } from "../../contexts/WorkspaceContext";

export const WorkspaceHeader: React.FunctionComponent = () => {
  const workspaceCtx = useContext(WorkspaceContext);

  return (
    <>
      <Box bg="brand.9" c="white" style={contentStyles}>
        <Box className="tre-workspace-header">
          <h4 style={{ fontWeight: "400" }}>
            <IconCube
              size={22}
              style={{
                marginRight: "8px",
                verticalAlign: "bottom",
              }}
            />
            {workspaceCtx.workspace?.properties?.display_name}
          </h4>
        </Box>
      </Box>
    </>
  );
};

const contentStyles: React.CSSProperties = {
  lineHeight: "15px",
  padding: "0 20px",
  boxShadow: "0 1px 8px 0px #ccc",
};
