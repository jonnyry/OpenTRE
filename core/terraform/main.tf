resource "azurerm_resource_group" "core" {
  location = var.azure_location
  name     = "rg-${var.opentreid}-core"
  tags = {
    opentre_id = var.opentreid
    managed_by = "opentofu"
  }
}


# ── Layer 0: Foundation ──────────────────────────────────────────
module "network" {
  source              = "./network"
  opentreid           = var.opentreid
  location            = var.azure_location
  resource_group_name = azurerm_resource_group.core.name
  core_address_space  = var.core_address_space
}

# ── Layer 1: Platform primitives ─────────────────────────────────
module "azure-monitor" {
  source                                   = "./azure-monitor"
  opentreid                                = var.opentreid
  location                                 = var.azure_location
  resource_group_name                      = azurerm_resource_group.core.name
  shared_subnet_id                         = module.network.shared_subnet_id
  azure_monitor_dns_zone_id                = module.network.azure_monitor_dns_zone_id
  azure_monitor_oms_opinsights_dns_zone_id = module.network.azure_monitor_oms_opinsights_dns_zone_id
  azure_monitor_ods_opinsights_dns_zone_id = module.network.azure_monitor_ods_opinsights_dns_zone_id
  azure_monitor_agentsvc_dns_zone_id       = module.network.azure_monitor_agentsvc_dns_zone_id
  blob_core_dns_zone_id                    = module.network.blob_core_dns_zone_id
}

# ── Layer 2: Infrastructure services ─────────────────────────────

module "firewall" {
  source                         = "./firewall"
  opentreid                      = var.opentreid
  location                       = var.azure_location
  resource_group_name            = azurerm_resource_group.core.name
  firewall_sku                   = var.firewall_sku
  firewall_subnet_id             = module.network.azure_firewall_subnet_id
  firewall_management_subnet_id  = module.network.firewall_management_subnet_id
  route_table_name               = module.network.route_table_name
  log_analytics_workspace_id     = module.azure-monitor.log_analytics_workspace_id
  resource_processor_ip_group_id = module.network.resource_processor_ip_group_id
  web_app_ip_group_id            = module.network.web_app_ip_group_id
  airlock_processor_ip_group_id  = module.network.airlock_processor_ip_group_id
  shared_services_ip_group_id    = module.network.shared_services_ip_group_id
}

module "keyvault" {
  source                     = "./keyvault"
  opentreid                  = var.opentreid
  location                   = var.azure_location
  tenant_id                  = var.azure_tenant_id
  resource_group_name        = azurerm_resource_group.core.name
  log_analytics_workspace_id = module.azure-monitor.log_analytics_workspace_id
  shared_subnet_id           = module.network.shared_subnet_id
  vault_core_dns_zone_id     = module.network.vault_core_dns_zone_id
}

module "servicebus" {
  source                         = "./servicebus"
  opentreid                      = var.opentreid
  location                       = var.azure_location
  resource_group_name            = azurerm_resource_group.core.name
  airlock_events_subnet_id       = module.network.airlock_events_subnet_id
  airlock_notification_subnet_id = module.network.airlock_notification_subnet_id
  resource_processor_subnet_id   = module.network.resource_processor_subnet_id
  servicebus_dns_zone_id         = module.network.servicebus_dns_zone_id
  log_analytics_workspace_id     = module.azure-monitor.log_analytics_workspace_id
}

module "cosmos" {
  source              = "./cosmos"
  opentreid           = var.opentreid
  location            = var.azure_location
  resource_group_name = azurerm_resource_group.core.name
  shared_subnet_id    = module.network.shared_subnet_id
  cosmos_dns_zone_id  = module.network.cosmos_dns_zone_id
}

module "storage" {
  source                       = "./storage"
  opentreid                    = var.opentreid
  location                     = var.azure_location
  resource_group_name          = azurerm_resource_group.core.name
  deploy_resource_group_name   = var.deploy_resource_group_name
  deploy_storage_account_name  = var.deploy_storage_account_name
  shared_subnet_id             = module.network.shared_subnet_id
  resource_processor_subnet_id = module.network.resource_processor_subnet_id
  blob_core_dns_zone_id        = module.network.blob_core_dns_zone_id
  file_core_dns_zone_id        = module.network.file_core_dns_zone_id
}

# ── Layer 3 — Application services ───────────────────────────────



# ── Layer 4 — Gateway ────────────────────────────────────────────

module "api-webapp" {
  source                     = "./api-webapp"
  opentreid                  = var.opentreid
  location                   = var.azure_location
  subscription_id            = var.azure_subscription_id
  resource_group_name        = azurerm_resource_group.core.name
  deploy_resource_group_name = var.deploy_resource_group_name
  key_vault_id               = module.keyvault.key_vault_id
  acr_name                   = var.acr_name
  cosmosdb_account_name      = module.cosmos.cosmosdb_account_name
  cosmosdb_account_id        = module.cosmos.cosmosdb_account_id
  servicebus_namespace_id    = module.servicebus.servicebus_namespace_id
}


# ── Layer 5 — Other stuff ────────────────────────────────────────