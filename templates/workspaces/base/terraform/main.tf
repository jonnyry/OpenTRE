resource "azurerm_resource_group" "ws" {
  location = var.azure_location
  name     = local.resource_group_name
}

# ─────────────────────────────────────────────────────────────────
# ── Layer 0 ──────────────────────────────────────────────────────
# ─────────────────────────────────────────────────────────────────

module "network" {
  source                   = "./network"
  tre_id                   = var.tre_id
  tre_resource_id          = var.tre_resource_id
  location                 = var.azure_location
  ws_resource_group_name   = azurerm_resource_group.ws.name
  core_resource_group_name = var.core_resource_group_name
  core_resource_group_id   = data.azurerm_resource_group.core.id
  address_spaces           = var.address_spaces
}

module "aad" {
  source                         = "./aad"
  ws_resource_group_id           = azurerm_resource_group.ws.id
  workspace_resource_name_suffix = local.workspace_resource_name_suffix
  workspace_owner_object_id      = var.workspace_owner_object_id
  api_principal_id               = data.azurerm_user_assigned_identity.api_id.principal_id
  core_api_client_id             = var.core_api_client_id
  ui_client_id                   = var.ui_client_id
  aad_redirect_uris              = var.aad_redirect_uris
  create_aad_groups              = var.create_aad_groups
  auto_grant_workspace_consent   = var.auto_grant_workspace_consent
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
  tre_id                                   = var.tre_id
  tre_resource_id                          = var.tre_resource_id
  location                                 = var.azure_location
  ws_resource_group_name                   = azurerm_resource_group.ws.name
  ws_resource_group_id                     = azurerm_resource_group.ws.id
  workspace_subnet_id                      = module.network.services_subnet_id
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
  tre_id                                 = var.tre_id
  location                               = var.azure_location
  ws_resource_group_name                 = azurerm_resource_group.ws.name
  short_workspace_id                     = local.short_workspace_id
  services_subnet_id                     = module.network.services_subnet_id
  airlock_processor_subnet_id            = module.network.airlock_processor_subnet_id
  enable_airlock_malware_scanning        = var.enable_airlock_malware_scanning
  airlock_malware_scan_result_topic_name = var.enable_airlock_malware_scanning ? var.airlock_malware_scan_result_topic_name : null

  lifecycle {
    enabled = var.enable_airlock
  }
}

# ─────────────────────────────────────────────────────────────────
# ── Layer 2 ──────────────────────────────────────────────────────
# ─────────────────────────────────────────────────────────────────

module "keyvault" {
  source                             = "./keyvault"
  location                           = var.azure_location
  azure_tenant_id                    = var.auth_tenant_id
  ws_resource_group_name             = azurerm_resource_group.ws.name
  workspace_resource_name_suffix     = local.workspace_resource_name_suffix
  services_subnet_id                 = module.network.services_subnet_id
  vaultcore_dns_zone_id              = module.network.vaultcore_dns_zone_id
  log_analytics_workspace_id         = module.azure-monitor.log_analytics_workspace_id
  workspace_client_id                = module.aad.workspace_client_id
  workspace_client_secret            = module.aad.workspace_client_secret
  resource_processor_vm_principal_id = data.azurerm_user_assigned_identity.resource_processor_vm_id.principal_id
}
