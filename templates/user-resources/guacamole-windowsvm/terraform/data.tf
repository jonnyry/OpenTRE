data "azurerm_resource_group" "ws" {
  name = local.ws_resource_group_name
}

data "azurerm_resource_group" "core" {
  name = var.core_resource_group_name
}

data "azurerm_key_vault" "core" {
  name                = var.core_keyvault_name
  resource_group_name = var.core_resource_group_name
}

ephemeral "azurerm_key_vault_secret" "application_admin_client_id" {
  name         = local.kv_secret_name_application_admin_client_id
  key_vault_id = data.azurerm_key_vault.core.id
}

ephemeral "azurerm_key_vault_secret" "application_admin_client_secret" {
  name         = local.kv_secret_name_application_admin_client_secret
  key_vault_id = data.azurerm_key_vault.core.id
}

data "azurerm_virtual_network" "ws" {
  name                = local.ws_vnet_name
  resource_group_name = data.azurerm_resource_group.ws.name
}

data "azurerm_subnet" "services" {
  name                 = "ServicesSubnet"
  virtual_network_name = data.azurerm_virtual_network.ws.name
  resource_group_name  = data.azurerm_resource_group.ws.name
}

data "azurerm_key_vault" "ws" {
  name                = local.ws_keyvault_name
  resource_group_name = data.azurerm_resource_group.ws.name
}

data "azurerm_storage_account" "stg" {
  name                = local.ws_storage_name
  resource_group_name = data.azurerm_resource_group.ws.name
}

data "azurerm_linux_web_app" "guacamole" {
  name                = local.guacamole_service_id
  resource_group_name = data.azurerm_resource_group.ws.name
}

data "azurerm_public_ip" "core_app_gateway_ip" {
  name                = local.core_app_gateway_id
  resource_group_name = data.azurerm_resource_group.core.name
}

data "azuread_user" "user" {
  object_id = var.owner_id

  lifecycle {
    enabled = local.is_admin_username_empty
  }
}
