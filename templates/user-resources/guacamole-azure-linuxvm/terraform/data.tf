//
// core resources
//

data "azurerm_resource_group" "core" {
  name = var.core_resource_group_name
}

data "azurerm_public_ip" "core_app_gateway_ip" {
  name                = local.core_app_gateway_pip_name
  resource_group_name = data.azurerm_resource_group.core.name
}

data "azurerm_key_vault" "core_keyvault" {
  name                = var.core_keyvault_name
  resource_group_name = data.azurerm_resource_group.core.name
}


ephemeral "azurerm_key_vault_secret" "application_admin_client_id" {
  name         = local.kv_secret_name_application_admin_client_id
  key_vault_id = data.azurerm_key_vault.core_keyvault.id
}

ephemeral "azurerm_key_vault_secret" "application_admin_client_secret" {
  name         = local.kv_secret_name_application_admin_client_secret
  key_vault_id = data.azurerm_key_vault.core_keyvault.id
}

data "azuread_user" "user" {
  object_id = var.owner_id

  lifecycle {
    enabled = local.is_admin_username_empty
  }
}

//
// workspace resources
//

data "azurerm_resource_group" "ws" {
  name = local.ws_resource_group_name
}

data "azurerm_virtual_network" "ws_vnet" {
  name                = local.ws_vnet_name
  resource_group_name = data.azurerm_resource_group.ws.name
}

data "azurerm_subnet" "services" {
  name                 = "ServicesSubnet"
  virtual_network_name = data.azurerm_virtual_network.ws_vnet.name
  resource_group_name  = data.azurerm_resource_group.ws.name
}

data "azurerm_key_vault" "ws_keyvault" {
  name                = local.ws_keyvault_name
  resource_group_name = data.azurerm_resource_group.ws.name
}

data "azurerm_linux_web_app" "ws_guacamole" {
  name                = local.ws_guacamole_service_name
  resource_group_name = data.azurerm_resource_group.ws.name
}

data "azurerm_storage_account" "ws_storage" {
  name                = local.ws_storage_name
  resource_group_name = data.azurerm_resource_group.ws.name
}

