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

data "azurerm_storage_account" "airlock_processor_func_app" {
  name                = var.airlock_processor_storage_account_name
  resource_group_name = var.core_resource_group_name
}

data "azurerm_eventgrid_topic" "scan_result" {
  name                = var.airlock_malware_scan_result_topic_name
  resource_group_name = var.core_resource_group_name

  lifecycle {
    enabled = var.enable_airlock_malware_scanning
  }
}
