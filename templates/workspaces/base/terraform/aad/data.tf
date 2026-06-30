data "azuread_service_principal" "core_api" {
  client_id = var.core_api_client_id
}

data "azuread_client_config" "current" {}

data "azuread_service_principal" "ui" {
  client_id = var.ui_client_id
}
