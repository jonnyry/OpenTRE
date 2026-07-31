resource "azurerm_resource_group" "ws" {
  location = var.azure_location
  name     = local.resource_group_name
}

# ─────────────────────────────────────────────────────────────────
# ── Layer 0 ──────────────────────────────────────────────────────
# ─────────────────────────────────────────────────────────────────

module "network" {
  source                         = "./network"
  location                       = var.azure_location
  ws_resource_group_name         = azurerm_resource_group.ws.name
  core_resource_group_name       = var.core_resource_group_name
  core_resource_group_id         = data.azurerm_resource_group.core.id
  workspace_resource_name_suffix = local.workspace_resource_name_suffix
  core_vnet_name                 = local.core_vnet_name
  core_route_table_name          = local.core_route_table_name
  core_app_gw_pip_name           = local.core_app_gw_pip_name
  core_dns_policy_name           = local.core_dns_policy_name
  address_spaces                 = var.address_spaces
  enable_dns_policy              = var.enable_dns_policy
}

module "aad" {
  source                         = "./aad"
  core_resource_group_name       = var.core_resource_group_name
  ws_resource_group_id           = azurerm_resource_group.ws.id
  workspace_resource_name_suffix = local.workspace_resource_name_suffix
  workspace_owner_object_id      = var.workspace_owner_object_id
  api_client_id                  = var.api_client_id
  ui_client_id                   = var.ui_client_id
  aad_redirect_uris              = var.aad_redirect_uris
  create_aad_groups              = var.create_aad_groups
  auto_grant_workspace_consent   = var.auto_grant_workspace_consent
  api_msi_name                   = local.api_msi_name
}

module "backup" {
  source                         = "./backup"
  location                       = var.azure_location
  ws_resource_group_name         = azurerm_resource_group.ws.name
  workspace_resource_name_suffix = local.workspace_resource_name_suffix
  // todo wire in backup vault DNS zone for PE

  lifecycle {
    enabled = var.enable_backup
  }
}

module "app-service" {
  source                 = "./app-service"
  tre_resource_id        = var.tre_resource_id
  azure_location         = var.azure_location
  ws_resource_group_name = azurerm_resource_group.ws.name
  app_service_plan_sku   = var.app_service_plan_sku
}

# ─────────────────────────────────────────────────────────────────
# ── Layer 1 ──────────────────────────────────────────────────────
# ─────────────────────────────────────────────────────────────────

module "azure-monitor" {
  source                                   = "./azure-monitor"
  location                                 = var.azure_location
  ws_resource_group_name                   = azurerm_resource_group.ws.name
  ws_resource_group_id                     = azurerm_resource_group.ws.id
  workspace_subnet_id                      = module.network.services_subnet_id
  workspace_resource_name_suffix           = local.workspace_resource_name_suffix
  azure_monitor_dns_zone_id                = module.network.azure_monitor_dns_zone_id
  azure_monitor_oms_opinsights_dns_zone_id = module.network.azure_monitor_oms_opinsights_dns_zone_id
  azure_monitor_ods_opinsights_dns_zone_id = module.network.azure_monitor_ods_opinsights_dns_zone_id
  azure_monitor_agentsvc_dns_zone_id       = module.network.azure_monitor_agentsvc_dns_zone_id
  blob_core_dns_zone_id                    = module.network.blobcore_dns_zone_id
}

module "storage" {
  source                         = "./storage"
  subscription_id                = var.azure_subscription_id
  azure_location                 = var.azure_location
  ws_resource_group_name         = azurerm_resource_group.ws.name
  workspace_resource_name_suffix = local.workspace_resource_name_suffix
  services_subnet_id             = module.network.services_subnet_id
  blobcore_dns_zone_id           = module.network.blobcore_dns_zone_id
  dfscore_dns_zone_id            = module.network.dfscore_dns_zone_id
  filecore_dns_zone_id           = module.network.filecore_dns_zone_id
  shared_storage_quota           = var.shared_storage_quota
  storage_account_redundancy     = var.storage_account_redundancy
  enable_backup                  = var.enable_backup
  backup_vault_name              = var.enable_backup ? module.backup.vault_name : ""
  fileshare_backup_policy_id     = var.enable_backup ? module.backup.fileshare_backup_policy_id : ""
}

module "airlock" {
  source                                 = "./airlock"
  azure_tenant_id                        = var.azure_tenant_id
  azure_subscription_id                  = var.azure_subscription_id
  location                               = var.azure_location
  core_resource_group_name               = var.core_resource_group_name
  ws_resource_group_name                 = azurerm_resource_group.ws.name
  short_workspace_id                     = local.short_workspace_id
  workspace_resource_name_suffix         = local.workspace_resource_name_suffix
  api_msi_name                           = local.api_msi_name
  airlock_msi_name                       = local.airlock_msi_name
  airlock_processor_storage_account_name = local.airlock_processor_storage_account_name
  blob_created_topic_name                = local.blob_created_topic_name
  enable_airlock_malware_scanning        = var.enable_airlock_malware_scanning
  airlock_malware_scan_result_topic_name = var.enable_airlock_malware_scanning ? local.airlock_malware_scan_result_topic_name : null
  services_subnet_id                     = module.network.services_subnet_id
  airlock_processor_subnet_id            = module.network.airlock_processor_subnet_id

  lifecycle {
    enabled = var.enable_airlock
  }
}

# ─────────────────────────────────────────────────────────────────
# ── Layer 2 ──────────────────────────────────────────────────────
# ─────────────────────────────────────────────────────────────────

module "keyvault" {
  source                         = "./keyvault"
  core_resource_group_name       = var.core_resource_group_name
  location                       = var.azure_location
  azure_tenant_id                = var.azure_tenant_id
  ws_resource_group_name         = azurerm_resource_group.ws.name
  workspace_resource_name_suffix = local.workspace_resource_name_suffix
  services_subnet_id             = module.network.services_subnet_id
  vaultcore_dns_zone_id          = module.network.vaultcore_dns_zone_id
  log_analytics_workspace_id     = module.azure-monitor.log_analytics_workspace_id
  workspace_client_id            = module.aad.workspace_client_id
  workspace_client_secret        = module.aad.workspace_client_secret
  vmss_msi_name                  = local.vmss_msi_name
}
