# For recommended Azure private DNS zone names see https://docs.microsoft.com/azure/private-link/private-endpoint-dns#azure-services-dns-zone-configuration

# Azure Monitor requires 5 DNS zones:
# - privatelink.monitor.azure.com
# - privatelink.oms.opinsights.azure.com
# - privatelink.ods.opinsights.azure.com
# - privatelink.agentsvc.azure-automation.net
# - privatelink.blob.core.windows.net (used also by Storage module)
resource "azurerm_private_dns_zone" "azure_monitor" {
  name                = "privatelink.monitor.azure.com"
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "azure_monitor" {
  name                 = "azure-monitor-link"
  virtual_network_id   = azurerm_virtual_network.core.id
  private_dns_zone_id  = azurerm_private_dns_zone.azure_monitor.id
  registration_enabled = false
}

resource "azurerm_private_dns_zone" "azure_monitor_oms_opinsights" {
  name                = "privatelink.oms.opinsights.azure.com"
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "azure_monitor_oms_opinsights" {
  name                 = "azure-monitor-link"
  virtual_network_id   = azurerm_virtual_network.core.id
  private_dns_zone_id  = azurerm_private_dns_zone.azure_monitor_oms_opinsights.id
  registration_enabled = false
}

resource "azurerm_private_dns_zone" "azure_monitor_ods_opinsights" {
  name                = "privatelink.ods.opinsights.azure.com"
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "azure_monitor_ods_opinsights" {
  name                 = "azure-monitor-link"
  virtual_network_id   = azurerm_virtual_network.core.id
  private_dns_zone_id  = azurerm_private_dns_zone.azure_monitor_ods_opinsights.id
  registration_enabled = false
}

resource "azurerm_private_dns_zone" "azure_monitor_agentsvc" {
  name                = "privatelink.agentsvc.azure-automation.net"
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "azure_monitor_agentsvc" {
  name                 = "azure-monitor-link"
  virtual_network_id   = azurerm_virtual_network.core.id
  private_dns_zone_id  = azurerm_private_dns_zone.azure_monitor_agentsvc.id
  registration_enabled = false
}

# Blob DNS zone is used by both Azure Monitor and Storage modules
resource "azurerm_private_dns_zone" "blobcore" {
  name                = "privatelink.blob.core.windows.net"
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "blobcore" {
  name                = "blobcorelink"
  virtual_network_id  = azurerm_virtual_network.core.id
  private_dns_zone_id = azurerm_private_dns_zone.blobcore.id
}

resource "azurerm_private_dns_zone" "azurewebsites" {
  name                = "privatelink.azurewebsites.net"
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "azurewebsites" {
  virtual_network_id   = azurerm_virtual_network.core.id
  private_dns_zone_id  = azurerm_private_dns_zone.azurewebsites.id
  name                 = "azurewebsites-link"
  registration_enabled = false
}

resource "azurerm_private_dns_zone" "static_web" {
  name                = "privatelink.web.core.windows.net"
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "webcorelink" {
  name                = "staticwebcorelink"
  private_dns_zone_id = azurerm_private_dns_zone.static_web.id
  virtual_network_id  = azurerm_virtual_network.core.id
}

resource "azurerm_private_dns_zone" "filecore" {
  name                = "privatelink.file.core.windows.net"
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "filecorelink" {
  name                = "filecorelink"
  private_dns_zone_id = azurerm_private_dns_zone.filecore.id
  virtual_network_id  = azurerm_virtual_network.core.id
}

resource "azurerm_private_dns_zone" "vaultcore" {
  name                = "privatelink.vaultcore.azure.net"
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "vaultcorelink" {
  name                = "vaultcorelink"
  private_dns_zone_id = azurerm_private_dns_zone.vaultcore.id
  virtual_network_id  = azurerm_virtual_network.core.id
}

resource "azurerm_private_dns_zone" "azurecr" {
  name                = "privatelink.azurecr.io"
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "acrlink" {
  name                = "acrcorelink"
  private_dns_zone_id = azurerm_private_dns_zone.azurecr.id
  virtual_network_id  = azurerm_virtual_network.core.id
}

resource "azurerm_private_dns_zone" "eventgrid" {
  name                = "privatelink.eventgrid.azure.net"
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "eventgridlink" {
  name                = "eventgrid-link"
  private_dns_zone_id = azurerm_private_dns_zone.eventgrid.id
  virtual_network_id  = azurerm_virtual_network.core.id
}

resource "azurerm_private_dns_zone" "queuecore" {
  name                = "privatelink.queue.core.windows.net"
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "queuecore" {
  name                = "queuecorelink"
  private_dns_zone_id = azurerm_private_dns_zone.queuecore.id
  virtual_network_id  = azurerm_virtual_network.core.id
}

resource "azurerm_private_dns_zone" "tablecore" {
  name                = "privatelink.table.core.windows.net"
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "tablecore" {
  name                = "tablecorelink"
  private_dns_zone_id = azurerm_private_dns_zone.tablecore.id
  virtual_network_id  = azurerm_virtual_network.core.id
}

resource "azurerm_private_dns_zone" "postgres" {
  name                = "privatelink.postgres.database.azure.com"
  resource_group_name = var.resource_group_name
}

resource "azurerm_private_dns_zone_virtual_network_link" "postgreslink" {
  name                = "postgreslink"
  private_dns_zone_id = azurerm_private_dns_zone.postgres.id
  virtual_network_id  = azurerm_virtual_network.core.id
}
