resource "azurerm_eventgrid_topic" "step_result" {
  name                          = local.step_result_topic_name
  location                      = var.location
  resource_group_name           = var.resource_group_name
  public_network_access_enabled = false
  local_auth_enabled            = false

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_private_endpoint" "pe_step_result" {
  name                = "pe-eg-step-result-${var.opentreid}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.airlock_events_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group"
    private_dns_zone_ids = [var.eventgrid_dns_zone_id]
  }

  private_service_connection {
    name                           = "psc-eg-${var.opentreid}"
    private_connection_resource_id = azurerm_eventgrid_topic.step_result.id
    is_manual_connection           = false
    subresource_names              = ["topic"]
  }
}

resource "azurerm_eventgrid_topic" "status_changed" {
  name                          = local.status_changed_topic_name
  location                      = var.location
  resource_group_name           = var.resource_group_name
  public_network_access_enabled = false
  local_auth_enabled            = false

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_private_endpoint" "pe_status_changed" {
  name                = "pe-eg-status-changed-${var.opentreid}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.airlock_events_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group"
    private_dns_zone_ids = [var.eventgrid_dns_zone_id]
  }

  private_service_connection {
    name                           = "psc-eg-${var.opentreid}"
    private_connection_resource_id = azurerm_eventgrid_topic.status_changed.id
    is_manual_connection           = false
    subresource_names              = ["topic"]
  }
}

resource "azurerm_eventgrid_topic" "data_deletion" {
  name                = local.data_deletion_topic_name
  location            = var.location
  resource_group_name = var.resource_group_name
  local_auth_enabled  = false

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_private_endpoint" "pe_data_deletion" {
  name                = "pe-eg-data-deletion-${var.opentreid}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.airlock_events_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group"
    private_dns_zone_ids = [var.eventgrid_dns_zone_id]
  }

  private_service_connection {
    name                           = "psc-eg-${var.opentreid}"
    private_connection_resource_id = azurerm_eventgrid_topic.data_deletion.id
    is_manual_connection           = false
    subresource_names              = ["topic"]
  }
}

resource "azurerm_eventgrid_topic" "scan_result" {
  name                = local.scan_result_topic_name
  location            = var.location
  resource_group_name = var.resource_group_name

  # This is mandatory for the scan result to be published since private networks are not supported yet
  public_network_access_enabled = true
  local_auth_enabled            = false

  identity {
    type = "SystemAssigned"
  }

  lifecycle {
    enabled = var.enable_malware_scanning
  }
}

resource "azurerm_eventgrid_system_topic" "import_inprogress_blob_created" {
  name                = local.import_inprogress_sys_topic_name
  location            = var.location
  resource_group_name = var.resource_group_name
  source_resource_id  = azurerm_storage_account.sa_import_in_progress.id
  topic_type          = "Microsoft.Storage.StorageAccounts"

  identity {
    type = "SystemAssigned"
  }

  depends_on = [
    azurerm_storage_account.sa_import_in_progress
  ]
}

resource "azurerm_eventgrid_system_topic" "import_rejected_blob_created" {
  name                = local.import_rejected_sys_topic_name
  location            = var.location
  resource_group_name = var.resource_group_name
  source_resource_id  = azurerm_storage_account.sa_import_rejected.id
  topic_type          = "Microsoft.Storage.StorageAccounts"

  identity {
    type = "SystemAssigned"
  }

  depends_on = [
    azurerm_storage_account.sa_import_rejected,
  ]
}

resource "azurerm_eventgrid_system_topic" "import_blocked_blob_created" {
  name                = local.import_blocked_sys_topic_name
  location            = var.location
  resource_group_name = var.resource_group_name
  source_resource_id  = azurerm_storage_account.sa_import_blocked.id
  topic_type          = "Microsoft.Storage.StorageAccounts"

  identity {
    type = "SystemAssigned"
  }

  depends_on = [
    azurerm_storage_account.sa_import_blocked,
  ]
}

resource "azurerm_eventgrid_system_topic" "export_approved_blob_created" {
  name                = local.export_approved_sys_topic_name
  location            = var.location
  resource_group_name = var.resource_group_name
  source_resource_id  = azurerm_storage_account.sa_export_approved.id
  topic_type          = "Microsoft.Storage.StorageAccounts"

  identity {
    type = "SystemAssigned"
  }

  depends_on = [
    azurerm_storage_account.sa_export_approved,
  ]
}

resource "azurerm_eventgrid_topic" "airlock_notification" {
  name                          = local.notification_topic_name
  location                      = var.location
  resource_group_name           = var.resource_group_name
  public_network_access_enabled = false
  local_auth_enabled            = false

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_private_endpoint" "pe_airlock_notification" {
  name                = "pe-eg-airlock_notification-${var.opentreid}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.airlock_events_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group"
    private_dns_zone_ids = [var.eventgrid_dns_zone_id]
  }

  private_service_connection {
    name                           = "psc-eg-${var.opentreid}"
    private_connection_resource_id = azurerm_eventgrid_topic.airlock_notification.id
    is_manual_connection           = false
    subresource_names              = ["topic"]
  }
}

