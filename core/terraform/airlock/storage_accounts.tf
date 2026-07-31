resource "azurerm_storage_account" "sa_import_external" {
  name                              = local.import_external_storage_name
  location                          = var.location
  resource_group_name               = var.resource_group_name
  account_tier                      = "Standard"
  account_replication_type          = "LRS"
  cross_tenant_replication_enabled  = false
  shared_access_key_enabled         = false
  local_user_enabled                = false
  allow_nested_items_to_be_public   = false
  is_hns_enabled                    = false
  infrastructure_encryption_enabled = true
}

resource "azurerm_private_endpoint" "stg_import_external_pe" {
  name                = "pe-stg-import-external-blob-${var.opentreid}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.airlock_storage_subnet_id

  private_dns_zone_group {
    name                 = "pdzg-stg-import-external-blob-${var.opentreid}"
    private_dns_zone_ids = [var.blob_core_dns_zone_id]
  }

  private_service_connection {
    name                           = "psc-stg-import-external-blob-${var.opentreid}"
    private_connection_resource_id = azurerm_storage_account.sa_import_external.id
    is_manual_connection           = false
    subresource_names              = ["Blob"]
  }
}

resource "azurerm_storage_account" "sa_export_approved" {
  name                              = local.export_approved_storage_name
  location                          = var.location
  resource_group_name               = var.resource_group_name
  account_tier                      = "Standard"
  account_replication_type          = "LRS"
  cross_tenant_replication_enabled  = false
  shared_access_key_enabled         = false
  local_user_enabled                = false
  allow_nested_items_to_be_public   = false
  is_hns_enabled                    = false
  infrastructure_encryption_enabled = true
}

resource "azurerm_private_endpoint" "stg_export_approved_pe" {
  name                = "pe-stg-export-approved-blob-${var.opentreid}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.airlock_storage_subnet_id

  private_dns_zone_group {
    name                 = "pdzg-stg-export-approved-blob-${var.opentreid}"
    private_dns_zone_ids = [var.blob_core_dns_zone_id]
  }

  private_service_connection {
    name                           = "psc-stg-export-approved-blob-${var.opentreid}"
    private_connection_resource_id = azurerm_storage_account.sa_export_approved.id
    is_manual_connection           = false
    subresource_names              = ["Blob"]
  }
}

resource "azurerm_storage_account" "sa_import_in_progress" {
  name                              = local.import_in_progress_storage_name
  location                          = var.location
  resource_group_name               = var.resource_group_name
  account_tier                      = "Standard"
  account_replication_type          = "LRS"
  allow_nested_items_to_be_public   = false
  cross_tenant_replication_enabled  = false
  shared_access_key_enabled         = false
  local_user_enabled                = false
  is_hns_enabled                    = false
  infrastructure_encryption_enabled = true

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]


    dynamic "private_link_access" {
      for_each = var.enable_malware_scanning ? [1] : []
      content {
        endpoint_resource_id = "/subscriptions/${var.subscription_id}/providers/Microsoft.Security/datascanners/StorageDataScanner"
        endpoint_tenant_id   = var.tenant_id
      }
    }
  }
}

resource "azapi_resource_action" "enable_defender_for_storage" {
  type        = "Microsoft.Security/defenderForStorageSettings@2022-12-01-preview"
  resource_id = "${azurerm_storage_account.sa_import_in_progress.id}/providers/Microsoft.Security/defenderForStorageSettings/current"
  method      = "PUT"

  body = {
    properties = {
      isEnabled = true
      malwareScanning = {
        onUpload = {
          isEnabled     = true
          capGBPerMonth = 5000
        },
        scanResultsEventGridTopicResourceId = azurerm_eventgrid_topic.scan_result.id
      }
      sensitiveDataDiscovery = {
        isEnabled = false
      }
      overrideSubscriptionLevelSettings = true
    }
  }

  lifecycle {
    enabled = var.enable_malware_scanning
  }

  depends_on = [
    azurerm_eventgrid_system_topic.import_inprogress_blob_created
  ]
}

resource "azurerm_private_endpoint" "stg_import_inprogress_pe" {
  name                = "pe-stg-import-inprogress-blob-${var.opentreid}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.airlock_storage_subnet_id

  private_dns_zone_group {
    name                 = "pdzg-stg-import-inprogress-blob-${var.opentreid}"
    private_dns_zone_ids = [var.blob_core_dns_zone_id]
  }

  private_service_connection {
    name                           = "psc-stg-import-inprogress-blob-${var.opentreid}"
    private_connection_resource_id = azurerm_storage_account.sa_import_in_progress.id
    is_manual_connection           = false
    subresource_names              = ["Blob"]
  }
}


resource "azurerm_storage_account" "sa_import_rejected" {
  name                              = local.import_rejected_storage_name
  location                          = var.location
  resource_group_name               = var.resource_group_name
  account_tier                      = "Standard"
  account_replication_type          = "LRS"
  allow_nested_items_to_be_public   = false
  cross_tenant_replication_enabled  = false
  shared_access_key_enabled         = false
  local_user_enabled                = false
  is_hns_enabled                    = false
  infrastructure_encryption_enabled = true

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
  }
}

resource "azurerm_private_endpoint" "stg_import_rejected_pe" {
  name                = "pe-stg-import-rejected-blob-${var.opentreid}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.airlock_storage_subnet_id

  private_dns_zone_group {
    name                 = "pdzg-stg-import-rejected-blob-${var.opentreid}"
    private_dns_zone_ids = [var.blob_core_dns_zone_id]
  }

  private_service_connection {
    name                           = "psc-stg-import-rejected-blob-${var.opentreid}"
    private_connection_resource_id = azurerm_storage_account.sa_import_rejected.id
    is_manual_connection           = false
    subresource_names              = ["Blob"]
  }
}

resource "azurerm_storage_account" "sa_import_blocked" {
  name                              = local.import_blocked_storage_name
  location                          = var.location
  resource_group_name               = var.resource_group_name
  account_tier                      = "Standard"
  account_replication_type          = "LRS"
  allow_nested_items_to_be_public   = false
  cross_tenant_replication_enabled  = false
  shared_access_key_enabled         = false
  local_user_enabled                = false
  is_hns_enabled                    = false
  infrastructure_encryption_enabled = true

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
  }
}

resource "azurerm_private_endpoint" "stg_import_blocked_pe" {
  name                = "pe-stg-import-blocked-blob-${var.opentreid}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.airlock_storage_subnet_id

  private_dns_zone_group {
    name                 = "pdzg-stg-import-blocked-blob-${var.opentreid}"
    private_dns_zone_ids = [var.blob_core_dns_zone_id]
  }

  private_service_connection {
    name                           = "psc-stg-import-blocked-blob-${var.opentreid}"
    private_connection_resource_id = azurerm_storage_account.sa_import_blocked.id
    is_manual_connection           = false
    subresource_names              = ["Blob"]
  }
}
