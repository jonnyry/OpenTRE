resource "azurerm_storage_account" "stg" {
  name                              = lower(replace("sa${substr(var.workspace_resource_name_suffix, -8, -1)}", "-", ""))
  resource_group_name               = var.ws_resource_group_name
  location                          = var.azure_location
  account_tier                      = "Standard"
  account_replication_type          = var.storage_account_redundancy
  allow_nested_items_to_be_public   = false
  is_hns_enabled                    = true
  cross_tenant_replication_enabled  = false
  infrastructure_encryption_enabled = true

  blob_properties {
    delete_retention_policy {
      days = 14
    }
    container_delete_retention_policy {
      days = 14
    }
  }

  share_properties {
    retention_policy {
      days = 14
    }
  }
}

# Using AzAPI as AzureRM uses shared account key for Azure files operations
resource "azapi_resource" "shared_storage" {
  type      = "Microsoft.Storage/storageAccounts/fileServices/shares@2023-05-01"
  name      = "vm-shared-storage"
  parent_id = "${azurerm_storage_account.stg.id}/fileServices/default"
  body = {
    properties = {
      shareQuota       = var.shared_storage_quota
      enabledProtocols = "SMB"
    }
  }

  depends_on = [
    azurerm_private_endpoint.stgfilepe,
  ]
}

resource "azurerm_storage_container" "stgcontainer" {
  name                  = "datalake"
  storage_account_id    = azurerm_storage_account.stg.id
  container_access_type = "private"

  depends_on = [
    azurerm_private_endpoint.stgblobpe
  ]
}

resource "azurerm_storage_account_network_rules" "stgrules" {
  storage_account_id = azurerm_storage_account.stg.id
  default_action     = "Deny"
  bypass             = ["AzureServices"]
}

resource "azurerm_private_endpoint" "stgfilepe" {
  name                = "stgfilepe-${var.workspace_resource_name_suffix}"
  resource_group_name = var.ws_resource_group_name
  location            = var.azure_location
  subnet_id           = var.services_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group"
    private_dns_zone_ids = [var.filecore_dns_zone_id]
  }

  private_service_connection {
    name                           = "stgfilepesc-${var.workspace_resource_name_suffix}"
    private_connection_resource_id = azurerm_storage_account.stg.id
    is_manual_connection           = false
    subresource_names              = ["File"]
  }
}

resource "azurerm_private_endpoint" "stgblobpe" {
  name                = "stgblobpe-${var.workspace_resource_name_suffix}"
  resource_group_name = var.ws_resource_group_name
  location            = var.azure_location
  subnet_id           = var.services_subnet_id

  depends_on = [
    azurerm_private_endpoint.stgfilepe
  ]

  private_dns_zone_group {
    name                 = "private-dns-zone-group"
    private_dns_zone_ids = [var.blobcore_dns_zone_id]
  }

  private_service_connection {
    name                           = "stgblobpesc-${var.workspace_resource_name_suffix}"
    private_connection_resource_id = azurerm_storage_account.stg.id
    is_manual_connection           = false
    subresource_names              = ["Blob"]
  }
}

resource "azurerm_private_endpoint" "stgdfspe" {
  name                = "stgdfspe-${var.workspace_resource_name_suffix}"
  resource_group_name = var.ws_resource_group_name
  location            = var.azure_location
  subnet_id           = var.services_subnet_id

  depends_on = [
    azurerm_private_endpoint.stgblobpe
  ]

  private_dns_zone_group {
    name                 = "private-dns-zone-group"
    private_dns_zone_ids = [var.dfscore_dns_zone_id]
  }

  private_service_connection {
    name                           = "stgdfspesc-${var.workspace_resource_name_suffix}"
    private_connection_resource_id = azurerm_storage_account.stg.id
    is_manual_connection           = false
    subresource_names              = ["dfs"]
  }
}

resource "azurerm_backup_container_storage_account" "storage_account" {
  resource_group_name = var.ws_resource_group_name
  recovery_vault_name = var.backup_vault_name
  storage_account_id  = azurerm_storage_account.stg.id

  lifecycle {
    enabled = var.enable_backup
  }
}

resource "terraform_data" "wait_for_backup_cleanup" {
  input = {
    storage_account_id = "/subscriptions/${var.subscription_id}/resourceGroups/${var.ws_resource_group_name}/providers/Microsoft.Storage/storageAccounts/${azurerm_storage_account.stg.name}"
    subscription_id    = var.subscription_id
  }

  provisioner "local-exec" {
    when        = destroy
    interpreter = ["/bin/bash", "-c"]
    command     = <<EOT
set -euo pipefail
az login --identity
az account set --subscription "${self.input.subscription_id}"
echo "Checking for backup locks on storage account..."
for attempt in 1 2 3 4 5; do
  locks=$(az lock list --resource "${self.input.storage_account_id}" --query '[].id' -o tsv)
  if [ -z "$locks" ]; then
    echo "No locks found on storage account"
    sleep 30
    exit 0
  else
    echo "Attempt $attempt: Found locks, waiting for removal..."
    echo "$locks"
    if [ "$attempt" -lt 5 ]; then
      sleep 60
    else
      echo "Warning: Locks still present after 5 attempts, proceeding anyway"
      exit 0
    fi
  fi
done
EOT
  }

  depends_on = [
    azurerm_storage_container.stgcontainer,
    azapi_resource.shared_storage,
    azurerm_private_endpoint.stgdfspe,
    azurerm_private_endpoint.stgblobpe,
    azurerm_private_endpoint.stgfilepe

  ]

  lifecycle {
    enabled = var.enable_backup
  }
}

resource "azurerm_backup_protected_file_share" "file_share" {
  resource_group_name       = var.ws_resource_group_name
  recovery_vault_name       = var.backup_vault_name
  source_storage_account_id = azurerm_storage_account.stg.id
  source_file_share_name    = azapi_resource.shared_storage.name
  backup_policy_id          = var.fileshare_backup_policy_id

  depends_on = [
    azurerm_backup_container_storage_account.storage_account,
    azapi_resource.shared_storage,
    azurerm_private_endpoint.stgfilepe
  ]

  lifecycle {
    enabled = var.enable_backup
  }
}
