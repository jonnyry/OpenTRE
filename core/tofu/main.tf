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
  azure_location      = var.azure_location
  resource_group_name = azurerm_resource_group.core.name
  core_address_space  = var.core_address_space
}

# ── Layer 1: Platform primitives ─────────────────────────────────
# module "observability" { ... }
# module "identity"      { ... }

# ── Layer 2: Infrastructure services ─────────────────────────────
# module "firewall"  { ... }
# module "routing"   { ... }
# module "keyvault"  { ... }
# module "messaging" { ... }


# ── Layer 3 — Application services ───────────────────────────────


# ── Layer 4 — Gateway ────────────────────────────────────────────


# ── Layer 5 — Other stuff ────────────────────────────────────────