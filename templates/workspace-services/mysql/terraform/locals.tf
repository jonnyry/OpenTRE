locals {

  workspace_short_id             = substr(var.workspace_id, -4, -1)
  workspace_resource_name_suffix = "${var.tre_id}-ws-${local.workspace_short_id}"
  workspace_resource_group_name  = "rg-${local.workspace_resource_name_suffix}"
  workspace_vnet_name            = "vnet-${local.workspace_resource_name_suffix}"
  workspace_keyvault_name        = lower("kv-${substr(local.workspace_resource_name_suffix, -20, -1)}")

  service_short_id             = substr(var.tre_resource_id, -4, -1)
  service_resource_name_suffix = "${local.workspace_resource_name_suffix}-svc-${local.service_short_id}"

  mysql_server_name         = "mysql-${local.service_resource_name_suffix}"
  mysql_administrator_login = "mysqladmin"
  mysql_collation           = "utf8_general_ci"

  max_storage_gb = ceil(var.storage_mb / 1024)

  mysql_sku = {
    "B | 4GB 2vCores"   = { value = "B_Standard_B2s" },
    "GP | 8GB 2vCores"  = { value = "GP_Standard_D2ds_v4" },
    "BC | 16GB 2vCores" = { value = "MO_Standard_E2ds_v4" }
  }

  mysql_private_endpoint_name           = "pe-${azurerm_mysql_flexible_server.mysql.name}"
  mysql_private_service_connection_name = "psc-${azurerm_mysql_flexible_server.mysql.name}"
  mysql_username_keyvault_secret_name   = "${azurerm_mysql_flexible_server.mysql.name}-administrator-username"
  mysql_password_keyvault_secret_name   = "${azurerm_mysql_flexible_server.mysql.name}-administrator-password"
}
