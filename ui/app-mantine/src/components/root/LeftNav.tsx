import React, { useContext } from "react";
import { NavLink } from "@mantine/core";
import { IconApps, IconPuzzle, IconLock } from "@tabler/icons-react";
import { useLocation, useNavigate } from "react-router-dom";
import { AppRolesContext } from "../../contexts/AppRolesContext";
import { RoleName } from "../../models/roleNames";

export const LeftNav: React.FunctionComponent = () => {
  const navigate = useNavigate();
  const location = useLocation();
  const appRolesCtx = useContext(AppRolesContext);

  const isRequestsRoute = location.pathname.startsWith("/requests"); // ← True if URL starts with /requests

  return (
    <nav aria-label="TRE Left Navigation">
      <NavLink
        label="Workspaces"
        leftSection={<IconApps size={18} />}
        active={location.pathname === "/"}
        onClick={() => navigate("/")}
      />

      {/* show shared-services link if TRE Admin */}
      {appRolesCtx.roles.includes(RoleName.TREAdmin) && (
        <NavLink
          label="Shared Services"
          leftSection={<IconPuzzle size={18} />}
          active={location.pathname.startsWith("/shared-services")}
          onClick={() => navigate("/shared-services")}
        />
      )}

      <NavLink label="Requests" defaultOpened={isRequestsRoute} active={isRequestsRoute}>
        <NavLink
          label="Airlock"
          leftSection={<IconLock size={18} />}
          active={location.pathname.startsWith("/requests/airlock")}
          onClick={() => navigate("/requests/airlock")}
        />
      </NavLink>
    </nav>
  );
};
