data "azuread_service_principal" "api" {
  client_id = var.api_client_id
}

data "azuread_client_config" "current" {}

data "azuread_service_principal" "ui" {
  client_id = var.ui_client_id
}

data "azurerm_user_assigned_identity" "api_id" {
  name                = var.api_msi_name
  resource_group_name = var.core_resource_group_name
}

