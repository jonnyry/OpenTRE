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

module "api-identity" {
  source                     = "./api-identity"
  opentreid                  = var.opentreid
  location                   = var.azure_location
  subscription_id            = var.azure_subscription_id
  resource_group_name        = azurerm_resource_group.core.name
  deploy_resource_group_name = var.deploy_resource_group_name
  acr_name                   = var.acr_name
}

# ── Layer 2: Infrastructure services ─────────────────────────────

# module "firewall"  { ... }
# module "routing"   { ... }
# module "keyvault"  { ... }
# module "messaging" { ... }


# ── Layer 3 — Application services ───────────────────────────────


# ── Layer 4 — Gateway ────────────────────────────────────────────


# ── Layer 5 — Other stuff ────────────────────────────────────────