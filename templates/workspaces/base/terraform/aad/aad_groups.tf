resource "azuread_group" "workspace_owners" {
  display_name     = "${var.workspace_resource_name_suffix} Workspace Owners"
  security_enabled = true

  owners = [
    var.workspace_owner_object_id,
    data.azuread_service_principal.core_api.object_id,
    data.azuread_client_config.current.object_id
  ]

  lifecycle {
    enabled = var.create_aad_groups
  }
}

resource "azuread_group" "workspace_researchers" {
  display_name     = "${var.workspace_resource_name_suffix} Workspace Researchers"
  security_enabled = true

  owners = [
    var.workspace_owner_object_id,
    data.azuread_service_principal.core_api.object_id,
    data.azuread_client_config.current.object_id
  ]

  lifecycle {
    enabled = var.create_aad_groups
  }
}

resource "azuread_group" "workspace_airlock_managers" {
  display_name     = "${var.workspace_resource_name_suffix} Airlock Managers"
  security_enabled = true

  owners = [
    var.workspace_owner_object_id,
    data.azuread_service_principal.core_api.object_id,
    data.azuread_client_config.current.object_id
  ]

  lifecycle {
    enabled = var.create_aad_groups
  }
}

resource "azuread_group_member" "workspace_owner" {
  group_object_id  = azuread_group.workspace_owners.object_id
  member_object_id = var.workspace_owner_object_id

  lifecycle {
    enabled = var.create_aad_groups
  }
}

resource "azuread_app_role_assignment" "workspace_owners_group" {
  app_role_id         = azuread_service_principal.workspace.app_role_ids["WorkspaceOwner"]
  principal_object_id = azuread_group.workspace_owners.object_id
  resource_object_id  = azuread_service_principal.workspace.object_id

  lifecycle {
    enabled = var.create_aad_groups
  }
}

resource "azuread_app_role_assignment" "workspace_researchers_group" {
  app_role_id         = azuread_service_principal.workspace.app_role_ids["WorkspaceResearcher"]
  principal_object_id = azuread_group.workspace_researchers.object_id
  resource_object_id  = azuread_service_principal.workspace.object_id

  lifecycle {
    enabled = var.create_aad_groups
  }
}

resource "azuread_app_role_assignment" "workspace_airlock_managers_group" {
  app_role_id         = azuread_service_principal.workspace.app_role_ids["AirlockManager"]
  principal_object_id = azuread_group.workspace_airlock_managers.object_id
  resource_object_id  = azuread_service_principal.workspace.object_id

  lifecycle {
    enabled = var.create_aad_groups
  }
}
