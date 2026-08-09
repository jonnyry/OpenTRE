resource "random_password" "password" {
  length      = 20
  min_upper   = 2
  min_lower   = 2
  min_numeric = 2
  min_special = 2
}

resource "azurerm_mysql_flexible_server" "mysql" {
  name                         = local.mysql_server_name
  resource_group_name          = data.azurerm_resource_group.ws.name
  location                     = data.azurerm_resource_group.ws.location
  administrator_login          = local.mysql_administrator_login
  administrator_password       = random_password.password.result
  sku_name                     = local.mysql_sku[var.sql_sku].value
  version                      = "8.4"
  backup_retention_days        = 7
  geo_redundant_backup_enabled = false

  storage {
    size_gb = local.max_storage_gb
  }

  lifecycle {
    ignore_changes = [zone]
  }
}

resource "azurerm_mysql_flexible_database" "db" {
  name                = var.db_name
  resource_group_name = data.azurerm_resource_group.ws.name
  server_name         = azurerm_mysql_flexible_server.mysql.name
  charset             = "utf8"
  collation           = local.mysql_collation

  lifecycle {
    ignore_changes = [collation]
  }
}

resource "azurerm_private_endpoint" "mysql_private_endpoint" {
  name                = local.mysql_private_endpoint_name
  location            = data.azurerm_resource_group.ws.location
  resource_group_name = data.azurerm_resource_group.ws.name
  subnet_id           = data.azurerm_subnet.ws_services.id

  private_service_connection {
    name                           = local.mysql_private_service_connection_name
    private_connection_resource_id = azurerm_mysql_flexible_server.mysql.id
    subresource_names              = ["mysqlServer"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "privatelink.mysql.database.azure.com"
    private_dns_zone_ids = [data.azurerm_private_dns_zone.core_mysql.id]
  }
}

resource "azurerm_key_vault_secret" "db_username" {
  name         = local.mysql_username_keyvault_secret_name
  value        = local.mysql_administrator_login
  key_vault_id = data.azurerm_key_vault.ws.id
}

resource "azurerm_key_vault_secret" "db_password" {
  name         = local.mysql_password_keyvault_secret_name
  value        = random_password.password.result
  key_vault_id = data.azurerm_key_vault.ws.id
}
