
data "azurerm_virtual_network" "core" {
  name                = var.core_vnet_name
  resource_group_name = var.core_resource_group_name
}

data "azurerm_subnet" "core_webapps" {
  name                 = "WebAppSubnet"
  virtual_network_name = var.core_vnet_name
  resource_group_name  = var.core_resource_group_name
}

data "azurerm_subnet" "shared" {
  resource_group_name  = var.core_resource_group_name
  virtual_network_name = var.core_vnet_name
  name                 = "SharedSubnet"
}

data "azurerm_subnet" "bastion" {
  resource_group_name  = var.core_resource_group_name
  virtual_network_name = var.core_vnet_name
  name                 = "AzureBastionSubnet"
}

data "azurerm_subnet" "resourceprocessor" {
  resource_group_name  = var.core_resource_group_name
  virtual_network_name = var.core_vnet_name
  name                 = "ResourceProcessorSubnet"
}

data "azurerm_subnet" "airlockprocessor" {
  resource_group_name  = var.core_resource_group_name
  virtual_network_name = var.core_vnet_name
  name                 = "AirlockProcessorSubnet"
}

data "azurerm_route_table" "rt" {
  name                = var.core_route_table_name
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "azurewebsites" {
  name                = "privatelink.azurewebsites.net"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "filecore" {
  name                = "privatelink.file.core.windows.net"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "blobcore" {
  name                = "privatelink.blob.core.windows.net"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "dfscore" {
  name                = "privatelink.dfs.core.windows.net"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "vaultcore" {
  name                = "privatelink.vaultcore.azure.net"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "azurecr" {
  name                = "privatelink.azurecr.io"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "azureml" {
  name                = "privatelink.api.azureml.ms"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "azuremlcert" {
  name                = "privatelink.cert.api.azureml.ms"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "notebooks" {
  name                = "privatelink.notebooks.azure.net"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "mysql" {
  name                = "privatelink.mysql.database.azure.com"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "postgres" {
  name                = "privatelink.postgres.database.azure.com"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "azuresql" {
  name                = "privatelink.database.windows.net"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "openai" {
  name                = "privatelink.openai.azure.com"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "cognitiveservices" {
  name                = "privatelink.cognitiveservices.azure.com"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "health" {
  name                = "privatelink.azurehealthcareapis.com"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "dicom" {
  name                = "privatelink.dicom.azurehealthcareapis.com"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "databricks" {
  name                = "privatelink.azuredatabricks.net"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_public_ip" "app_gateway_ip" {
  name                = var.core_app_gw_pip_name
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "nexus" {
  name                = "nexus-${data.azurerm_public_ip.app_gateway_ip.fqdn}"
  resource_group_name = var.core_resource_group_name
}

