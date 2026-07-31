data "azurerm_virtual_network" "core" {
  name                = var.core_vnet_name
  resource_group_name = var.core_resource_group_name
}

data "azurerm_subnet" "shared" {
  resource_group_name  = var.core_resource_group_name
  virtual_network_name = data.azurerm_virtual_network.core.name
  name                 = "SharedSubnet"
}

data "azurerm_key_vault" "kv" {
  name                = var.core_keyvault_name
  resource_group_name = var.core_resource_group_name
}

data "azurerm_key_vault_certificate" "nexus_cert" {
  name         = var.ssl_cert_name
  key_vault_id = data.azurerm_key_vault.kv.id
}

data "azurerm_storage_account" "nexus" {
  name                = var.core_storage_account_name
  resource_group_name = var.core_resource_group_name
}

data "azurerm_resource_group" "rg" {
  name = var.core_resource_group_name
}

data "azurerm_public_ip" "app_gateway_ip" {
  name                = local.app_gateway_public_ip_name
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "nexus" {
  name                = "nexus-${data.azurerm_public_ip.app_gateway_ip.fqdn}"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_container_registry" "mgmt_acr" {
  name                = var.acr_name
  resource_group_name = var.mgmt_resource_group_name
}
