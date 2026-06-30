resource "random_uuid" "oauth2_user_impersonation_id" {}
resource "random_uuid" "app_role_workspace_owner_id" {}
resource "random_uuid" "app_role_workspace_researcher_id" {}
resource "random_uuid" "app_role_workspace_airlock_manager_id" {}

resource "azuread_application" "workspace" {
  display_name    = var.workspace_resource_name_suffix
  identifier_uris = ["api://${var.workspace_resource_name_suffix}"]
  owners = [
    data.azuread_client_config.current.object_id,
    data.azuread_service_principal.core_api.object_id
  ]

  api {
    mapped_claims_enabled          = true
    requested_access_token_version = 2

    oauth2_permission_scope {
      admin_consent_description  = "Allow the app to access the Workspace API on behalf of the signed-in user."
      admin_consent_display_name = "Access the Workspace API on behalf of signed-in user"
      enabled                    = true
      id                         = random_uuid.oauth2_user_impersonation_id.result
      type                       = "User"
      user_consent_description   = "Allow the app to access the Workspace API on your behalf."
      user_consent_display_name  = "Access the Workspace API"
      value                      = "user_impersonation"
    }
  }

  app_role {
    allowed_member_types = ["User", "Application"]
    description          = "Provides workspace owners access to the Workspace."
    display_name         = "Workspace Owner"
    enabled              = true
    id                   = random_uuid.app_role_workspace_owner_id.result
    value                = "WorkspaceOwner"
  }

  app_role {
    allowed_member_types = ["User", "Application"]
    description          = "Provides researchers access to the Workspace."
    display_name         = "Workspace Researcher"
    enabled              = true
    id                   = random_uuid.app_role_workspace_researcher_id.result
    value                = "WorkspaceResearcher"
  }

  app_role {
    allowed_member_types = ["User", "Application"]
    description          = "Provides airlock managers access to the Workspace and ability to review airlock requests."
    display_name         = "Airlock Manager"
    enabled              = true
    id                   = random_uuid.app_role_workspace_airlock_manager_id.result
    value                = "AirlockManager"
  }

  feature_tags {
    enterprise = true
  }

  optional_claims {
    id_token {
      name      = "ipaddr"
      essential = false
    }

    id_token {
      name      = "email"
      essential = false
    }
  }

  required_resource_access {
    resource_app_id = "00000003-0000-0000-c000-000000000000" # Microsoft Graph

    resource_access {
      id   = "64a6cdd6-aab1-4aaf-94b8-3cc8405e90d0" # Email
      type = "Scope"                                # Delegated
    }
    resource_access {
      id   = "37f7f235-527c-4136-accd-4a02d197296e" # Openid
      type = "Scope"                                # Delegated
    }
    resource_access {
      id   = "14dad69e-099b-42c9-810b-d002981feec1" # Profile
      type = "Scope"                                # Delegated
    }
  }

  web {
    redirect_uris = jsondecode(var.aad_redirect_uris)[*].value
  }
}

resource "azuread_service_principal" "workspace" {
  client_id                    = azuread_application.workspace.client_id
  app_role_assignment_required = false
  owners = [
    data.azuread_client_config.current.object_id,
    var.workspace_owner_object_id,
    data.azuread_service_principal.core_api.object_id
  ]

  feature_tags {
    enterprise = true
  }
}

resource "azuread_service_principal_delegated_permission_grant" "ui" {
  service_principal_object_id          = data.azuread_service_principal.ui.object_id
  resource_service_principal_object_id = azuread_service_principal.workspace.object_id
  claim_values                         = ["user_impersonation"]

  lifecycle {
    enabled = var.auto_grant_workspace_consent
  }
}

resource "azuread_service_principal_password" "workspace" {
  service_principal_id = azuread_service_principal.workspace.id
}

resource "azuread_app_role_assignment" "workspace_owner" {
  app_role_id         = azuread_service_principal.workspace.app_role_ids["WorkspaceOwner"]
  principal_object_id = var.workspace_owner_object_id
  resource_object_id  = azuread_service_principal.workspace.object_id
}
