data "azurerm_user_assigned_identity" "airlock_id" {
  name                = var.airlock_msi_name
  resource_group_name = var.core_resource_group_name
}

data "azurerm_user_assigned_identity" "api_id" {
  name                = var.api_msi_name
  resource_group_name = var.core_resource_group_name
}

data "azurerm_private_dns_zone" "blobcore" {
  name                = "privatelink.blob.core.windows.net"
  resource_group_name = var.core_resource_group_name
}

data "azurerm_servicebus_namespace" "airlock_sb" {
  name                = var.sb_name
  resource_group_name = var.core_resource_group_name
}

data "azurerm_servicebus_topic" "blob_created" {
  name         = var.blob_created_topic_name
  namespace_id = data.azurerm_servicebus_namespace.airlock_sb.id
}

data "azurerm_eventgrid_topic" "scan_result" {
  name                = var.airlock_malware_scan_result_topic_name
  resource_group_name = var.core_resource_group_name

  lifecycle {
    enabled = var.enable_airlock_malware_scanning
  }
}
