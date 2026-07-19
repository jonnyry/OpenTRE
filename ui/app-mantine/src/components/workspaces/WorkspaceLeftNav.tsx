import React, { useContext } from "react";
import { NavLink } from "@mantine/core";
import { useLocation, useNavigate } from "react-router-dom";
import { ApiEndpoint } from "../../models/apiEndpoints";
import { WorkspaceService } from "../../models/workspaceService";
import { WorkspaceContext } from "../../contexts/WorkspaceContext";
import { SharedService } from "../../models/sharedService";
import { successStates } from "../../models/operation";

// TODO:
// - active item is sometimes lost

interface WorkspaceLeftNavProps {
  workspaceServices: Array<WorkspaceService>;
  sharedServices: Array<SharedService>;
  setWorkspaceService: (workspaceService: WorkspaceService) => void;
  addWorkspaceService: (w: WorkspaceService) => void;
  isTREAdminUser: boolean;
}

export const WorkspaceLeftNav: React.FunctionComponent<
  WorkspaceLeftNavProps
> = (props: WorkspaceLeftNavProps) => {
  const navigate = useNavigate();
  const location = useLocation();
  const workspaceCtx = useContext(WorkspaceContext);

  if (!workspaceCtx.workspace.id) {
    return <nav aria-label="TRE Workspace Left Navigation" style={navStyles} />;
  }

  const wsBase = `/${ApiEndpoint.Workspaces}/${workspaceCtx.workspace.id}`;
  const servicesBase = `${wsBase}/${ApiEndpoint.WorkspaceServices}`;
  const sharedBase = `${wsBase}/${ApiEndpoint.SharedServices}`;
  const airlockBase = `${wsBase}/${ApiEndpoint.AirlockRequests}`;
  const usersBase = `${wsBase}/${ApiEndpoint.Users}`;

  const goTo = (url: string, selectedService?: WorkspaceService) => {
    if (selectedService) {
      props.setWorkspaceService(selectedService);
    }
    navigate(url);
  };

  return (
    <nav aria-label="TRE Workspace Left Navigation" style={navStyles}>
      {!props.isTREAdminUser && (
        <>
          <NavLink
            label="Overview"
            active={location.pathname === wsBase}
            onClick={() => goTo(wsBase)}
          />
          <NavLink
            label="Services"
            active={location.pathname === servicesBase}
            defaultOpened
            onClick={() => goTo(servicesBase)}
          >
            {props.workspaceServices.map((service) => {
              const url = `${servicesBase}/${service.id}`;
              return (
                <NavLink
                  key={service.id}
                  label={service.properties.display_name}
                  active={location.pathname.indexOf(service.id) !== -1}
                  onClick={() => goTo(url, service)}
                />
              );
            })}
          </NavLink>
          <NavLink
            label="Shared Services"
            active={location.pathname === sharedBase}
            defaultOpened={location.pathname.startsWith(sharedBase)}
            onClick={() => goTo(sharedBase)}
          >
            {props.sharedServices.map((service) => {
              const url = `${sharedBase}/${service.id}`;
              return (
                <NavLink
                  key={service.id}
                  label={service.properties.display_name}
                  active={location.pathname.indexOf(service.id) !== -1}
                  onClick={() => goTo(url)}
                />
              );
            })}
          </NavLink>

          {/* Only show airlock link if enabled for workspace */}
          {workspaceCtx.workspace.properties !== undefined &&
            workspaceCtx.workspace.properties.enable_airlock && (
              <NavLink
                label="Airlock"
                active={location.pathname.startsWith(airlockBase)}
                onClick={() => goTo(airlockBase)}
              />
            )}
        </>
      )}

      {/* Only add Users link if workspace is fully deployed */}
      {successStates.includes(workspaceCtx.workspace.deploymentStatus) && (
        <NavLink
          label="Users"
          active={location.pathname.startsWith(usersBase)}
          onClick={() => goTo(usersBase)}
        />
      )}
    </nav>
  );
};

const navStyles: React.CSSProperties = {
  boxSizing: "border-box",
  border: "1px solid #eee",
  paddingBottom: 40,
};
