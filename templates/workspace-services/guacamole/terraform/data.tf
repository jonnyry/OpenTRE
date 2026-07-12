data "local_file" "version" {
  filename = "${path.module}/../guacamole-server/docker/version.txt"
}

data "azurerm_resource_group" "ws" {
  name                = local.ws_resource_group_name
}

data "azurerm_virtual_network" "ws" {
  name                = local.ws_vnet_name
  resource_group_name = data.azurerm_resource_group.ws.name
}

data "azurerm_subnet" "web_apps" {
  name                 = "WebAppsSubnet"
  virtual_network_name = data.azurerm_virtual_network.ws.name
  resource_group_name  = data.azurerm_resource_group.ws.name
}

data "azurerm_subnet" "services" {
  name                 = "ServicesSubnet"
  virtual_network_name = data.azurerm_virtual_network.ws.name
  resource_group_name  = data.azurerm_resource_group.ws.name
}

data "azurerm_private_dns_zone" "azurewebsites" {
  name                = "privatelink.azurewebsites.net"
  resource_group_name = data.azurerm_resource_group.ws.name
}

data "azurerm_key_vault" "ws" {
  name                = local.ws_keyvault_name
  resource_group_name = data.azurerm_resource_group.ws.name
}

data "azurerm_key_vault_secret" "aad_tenant_id" {
  name         = "auth-tenant-id"
  key_vault_id = data.azurerm_key_vault.ws.id
}

data "azurerm_key_vault_secret" "workspace_client_id" {
  name         = "workspace-client-id"
  key_vault_id = data.azurerm_key_vault.ws.id
}

data "azurerm_key_vault_secret" "workspace_client_secret" {
  name         = "workspace-client-secret"
  key_vault_id = data.azurerm_key_vault.ws.id
}

data "azurerm_container_registry" "acr" {
  name                = var.acr_name
  resource_group_name = var.mgmt_resource_group_name
}

data "azurerm_log_analytics_workspace" "core" {
  name                = var.core_log_analytics_workspace_name
  resource_group_name = var.core_resource_group_name
}

data "azurerm_application_insights" "ws" {
  name                = local.ws_app_insights_name
  resource_group_name = data.azurerm_resource_group.ws.name
}

data "azurerm_service_plan" "workspace" {
  name                = local.ws_app_service_plan_name
  resource_group_name = data.azurerm_resource_group.ws.name
}

data "azurerm_monitor_diagnostic_categories" "guacamole" {
  resource_id = azurerm_linux_web_app.guacamole.id
  depends_on = [azurerm_linux_web_app.guacamole]
}
