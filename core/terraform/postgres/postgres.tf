resource "azurerm_postgresql_flexible_server" "pg" {
  name                          = var.postgres_server_name
  resource_group_name           = var.resource_group_name
  location                      = var.location
  version                       = local.postgres_version
  sku_name                      = var.postgres_sku
  storage_mb                    = local.postgres_storage_mb
  public_network_access_enabled = false

  authentication {
    active_directory_auth_enabled = true
    password_auth_enabled         = false
    tenant_id                     = var.azure_tenant_id
  }

  lifecycle {
    ignore_changes = [zone] # https://github.com/hashicorp/terraform-provider-azurerm/issues/25538
  }
}

resource "azurerm_postgresql_flexible_server_database" "pg_opentre_db" {
  name      = var.opentre_db_name
  server_id = azurerm_postgresql_flexible_server.pg.id
  charset   = local.postgres_charset
  collation = local.postgres_collation
}

resource "azurerm_postgresql_flexible_server_database" "pg_opentre_queue_db" {
  name      = var.opentre_queue_db_name
  server_id = azurerm_postgresql_flexible_server.pg.id
  charset   = local.postgres_charset
  collation = local.postgres_collation

  depends_on = [azurerm_postgresql_flexible_server_database.pg_opentre_db]
}

resource "azurerm_postgresql_flexible_server_configuration" "pg_conf_azure_extensions" {
  name      = "azure.extensions"
  server_id = azurerm_postgresql_flexible_server.pg.id
  value     = local.postgres_allowed_extensions

  depends_on = [azurerm_postgresql_flexible_server_active_directory_administrator.pg_admin]
}

resource "azurerm_postgresql_flexible_server_configuration" "pg_conf_shared_preload_libraries" {
  name      = "shared_preload_libraries"
  server_id = azurerm_postgresql_flexible_server.pg.id
  value     = local.postgres_shared_preload_libraries

  depends_on = [azurerm_postgresql_flexible_server_configuration.pg_conf_azure_extensions]
}

resource "azurerm_postgresql_flexible_server_configuration" "pg_conf_stat_statements_track" {
  name      = "pg_stat_statements.track"
  server_id = azurerm_postgresql_flexible_server.pg.id
  value     = "top"

  depends_on = [azurerm_postgresql_flexible_server_configuration.pg_conf_shared_preload_libraries]
}

resource "azurerm_postgresql_flexible_server_configuration" "pg_conf_cron_database_name" {
  name      = "cron.database_name"
  server_id = azurerm_postgresql_flexible_server.pg.id
  value     = var.opentre_queue_db_name

  depends_on = [azurerm_postgresql_flexible_server_configuration.pg_conf_stat_statements_track]
}

resource "azurerm_postgresql_flexible_server_active_directory_administrator" "pg_admin" {
  server_name         = azurerm_postgresql_flexible_server.pg.name
  resource_group_name = var.resource_group_name
  tenant_id           = var.azure_tenant_id
  object_id           = var.administrator_object_id
  principal_name      = var.administrator_principal_name
  principal_type      = "Group"

  depends_on = [azurerm_postgresql_flexible_server_database.pg_opentre_queue_db]
}

resource "azurerm_private_endpoint" "pg_pe" {
  name                = local.postgres_pe_name
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.shared_subnet_id

  private_dns_zone_group {
    name                 = "private-dns-zone-group"
    private_dns_zone_ids = [var.postgres_dns_zone_id]
  }

  private_service_connection {
    name                           = local.postgres_psc_name
    private_connection_resource_id = azurerm_postgresql_flexible_server.pg.id
    is_manual_connection           = false
    subresource_names              = ["postgresqlServer"]
  }
}

resource "azurerm_management_lock" "lock_pg" {
  name       = local.postgres_lock
  scope      = azurerm_postgresql_flexible_server.pg.id
  lock_level = "CanNotDelete"
}
