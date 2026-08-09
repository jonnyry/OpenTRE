resource "random_password" "password" {
  length      = 20
  min_upper   = 2
  min_lower   = 2
  min_numeric = 2
  min_special = 2
}

resource "azurerm_mssql_server" "azuresql" {
  name                                 = local.azuresql_server_name
  resource_group_name                  = data.azurerm_resource_group.ws.name
  location                             = data.azurerm_resource_group.ws.location
  version                              = "12.0"
  administrator_login                  = local.azuresql_administrator_login
  administrator_login_password         = random_password.password.result
  minimum_tls_version                  = "1.2"
  public_network_access_enabled        = false
  outbound_network_restriction_enabled = true

  lifecycle { ignore_changes = [tags] }
}

resource "azurerm_mssql_database" "azuresqldatabase" {
  name         = var.db_name
  server_id    = azurerm_mssql_server.azuresql.id
  collation    = local.azuresql_collation
  license_type = "LicenseIncluded"
  max_size_gb  = var.storage_gb
  sku_name     = local.azuresql_sku[var.sql_sku].value
}

resource "azurerm_private_endpoint" "azuresql_private_endpoint" {
  name                = local.azuresql_private_endpoint_name
  location            = data.azurerm_resource_group.ws.location
  resource_group_name = data.azurerm_resource_group.ws.name
  subnet_id           = data.azurerm_subnet.ws_services.id

  private_service_connection {
    private_connection_resource_id = azurerm_mssql_server.azuresql.id
    name                           = local.azuresql_private_service_connection_name
    subresource_names              = ["sqlServer"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "privatelink.database.windows.net"
    private_dns_zone_ids = [data.azurerm_private_dns_zone.core_azuresql.id]
  }
}

resource "azurerm_key_vault_secret" "db_username" {
  name         = local.azuresql_username_keyvault_secret_name
  value        = local.azuresql_administrator_login
  key_vault_id = data.azurerm_key_vault.ws.id
}

resource "azurerm_key_vault_secret" "db_password" {
  name         = local.azuresql_password_keyvault_secret_name
  value        = random_password.password.result
  key_vault_id = data.azurerm_key_vault.ws.id
}
