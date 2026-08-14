resource "random_id" "hex4" {
  byte_length = 2
}

resource "azurerm_log_analytics_workspace" "core" {
  name                           = "log-${var.opentreid}-${random_id.hex4.hex}" // required while la workspace auth issue persists
  resource_group_name            = var.resource_group_name
  location                       = var.location
  retention_in_days              = 30
  sku                            = "PerGB2018"
  internet_ingestion_access_type = "Disabled"
}

resource "azurerm_storage_account" "az_monitor" {
  name                              = lower(replace("samonitor${var.opentreid}", "-", ""))
  resource_group_name               = var.resource_group_name
  location                          = var.location
  account_kind                      = "StorageV2"
  account_tier                      = "Standard"
  account_replication_type          = "LRS"
  allow_nested_items_to_be_public   = false
  cross_tenant_replication_enabled  = false
  local_user_enabled                = false
  infrastructure_encryption_enabled = true
  public_network_access_enabled     = true

  # unclear the implications on az-monitor, so leaving it for now.
  # shared_access_key_enabled        = false

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
  }
}

resource "azurerm_log_analytics_linked_storage_account" "workspace_storage_ingestion" {
  data_source_type    = "Ingestion"
  resource_group_name = var.resource_group_name
  workspace_id        = azurerm_log_analytics_workspace.core.id
  storage_account_ids = [azurerm_storage_account.az_monitor.id]
}

resource "azurerm_log_analytics_linked_storage_account" "workspace_storage_customlogs" {
  data_source_type    = "CustomLogs"
  resource_group_name = var.resource_group_name
  workspace_id        = azurerm_log_analytics_workspace.core.id
  storage_account_ids = [azurerm_storage_account.az_monitor.id]
}

resource "azurerm_monitor_private_link_scope" "ampls_core" {
  name                = "ampls-${var.opentreid}"
  resource_group_name = var.resource_group_name
}

resource "azurerm_monitor_private_link_scoped_service" "ampls_log_anaytics" {
  name                = "ampls-log-anaytics-service"
  resource_group_name = var.resource_group_name
  scope_name          = azurerm_monitor_private_link_scope.ampls_core.name
  linked_resource_id  = azurerm_log_analytics_workspace.core.id
}

resource "azurerm_application_insights" "core" {
  name                                = "appi-${var.opentreid}"
  location                            = var.location
  resource_group_name                 = var.resource_group_name
  workspace_id                        = azurerm_log_analytics_workspace.core.id
  application_type                    = "web"
  internet_ingestion_enabled          = false
  force_customer_storage_for_profiler = true
}

resource "azurerm_monitor_private_link_scoped_service" "ampls_app_insights" {
  name                = "ampls-app-insights-service"
  resource_group_name = var.resource_group_name
  scope_name          = azurerm_monitor_private_link_scope.ampls_core.name
  linked_resource_id  = azurerm_application_insights.core.id
}

resource "azurerm_private_endpoint" "azure_monitor_private_endpoint" {
  name                = "pe-ampls-${var.opentreid}"
  resource_group_name = var.resource_group_name
  location            = var.location
  subnet_id           = var.shared_subnet_id

  depends_on = [
    azurerm_monitor_private_link_scoped_service.ampls_log_anaytics,
    azurerm_monitor_private_link_scoped_service.ampls_app_insights
  ]

  private_service_connection {
    private_connection_resource_id = azurerm_monitor_private_link_scope.ampls_core.id
    name                           = "psc-ampls-${var.opentreid}"
    subresource_names              = ["azuremonitor"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name = "azure-monitor-private-dns-zone-group"

    private_dns_zone_ids = [
      var.azure_monitor_dns_zone_id,
      var.azure_monitor_oms_opinsights_dns_zone_id,
      var.azure_monitor_ods_opinsights_dns_zone_id,
      var.azure_monitor_agentsvc_dns_zone_id,
      var.blob_core_dns_zone_id
    ]
  }
}
