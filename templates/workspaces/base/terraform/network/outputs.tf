output "vnet_id" {
  value = azurerm_virtual_network.ws.id
}

output "services_subnet_id" {
  value = azurerm_subnet.services.id
}

output "airlock_processor_subnet_id" {
  value = data.azurerm_subnet.airlockprocessor.id
}

output "vaultcore_dns_zone_id" {
  value = data.azurerm_private_dns_zone.vaultcore.id
}

output "filecore_dns_zone_id" {
  value = data.azurerm_private_dns_zone.filecore.id
}

output "blobcore_dns_zone_id" {
  value = data.azurerm_private_dns_zone.blobcore.id
}

output "dfscore_dns_zone_id" {
  value = data.azurerm_private_dns_zone.dfscore.id
}

output "azure_monitor_dns_zone_id" {
  value = azurerm_private_dns_zone.azure_monitor.id
}

output "azure_monitor_oms_opinsights_dns_zone_id" {
  value = azurerm_private_dns_zone.azure_monitor_oms_opinsights.id
}

output "azure_monitor_ods_opinsights_dns_zone_id" {
  value = azurerm_private_dns_zone.azure_monitor_ods_opinsights.id
}

output "azure_monitor_agentsvc_dns_zone_id" {
  value = azurerm_private_dns_zone.azure_monitor_agentsvc.id
}

