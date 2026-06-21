resource "azurerm_cosmosdb_account" "tre_db_account" {
  name                          = "cosmos-${var.opentreid}"
  location                      = var.location
  resource_group_name           = var.resource_group_name
  offer_type                    = "Standard"
  kind                          = "GlobalDocumentDB"
  automatic_failover_enabled    = false
  public_network_access_enabled = false
  ip_range_filter               = local.azure_portal_cosmos_ips_list
  local_authentication_enabled  = false

  capabilities {
    name = "EnableServerless"
  }

  consistency_policy {
    consistency_level       = "BoundedStaleness"
    max_interval_in_seconds = 10
    max_staleness_prefix    = 200
  }

  geo_location {
    location          = var.location
    failover_priority = 0
  }
}

resource "azurerm_cosmosdb_sql_database" "tre_db" {
  name                = "AzureTRE"
  resource_group_name = var.resource_group_name
  account_name        = azurerm_cosmosdb_account.tre_db_account.name
}

resource "azurerm_management_lock" "tre_db" {
  name       = "tre-db-lock"
  scope      = azurerm_cosmosdb_sql_database.tre_db.id
  lock_level = "CanNotDelete"
  notes      = "Locked to prevent accidental deletion"
}

resource "azurerm_private_endpoint" "sspe" {
  name                = "pe-sql-${azurerm_cosmosdb_account.tre_db_account.name}"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.shared_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group"
    private_dns_zone_ids = [var.cosmos_dns_zone_id]
  }

  private_service_connection {
    name                           = "psc-sql-${azurerm_cosmosdb_account.tre_db_account.name}"
    private_connection_resource_id = azurerm_cosmosdb_account.tre_db_account.id
    is_manual_connection           = false
    subresource_names              = ["Sql"]
  }
}
