provider "azurerm" {
  storage_use_azuread             = true
  resource_provider_registrations = "none"

  features {
    key_vault {
      purge_soft_delete_on_destroy               = false
      purge_soft_deleted_secrets_on_destroy      = false
      purge_soft_deleted_certificates_on_destroy = false
      purge_soft_deleted_keys_on_destroy         = false
      recover_soft_deleted_key_vaults            = true
      recover_soft_deleted_secrets               = true
      recover_soft_deleted_certificates          = true
      recover_soft_deleted_keys                  = true
    }
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }

  enhanced_validation {
    resource_providers = false
    locations          = false
  }
}

provider "azuread" {
  client_id = var.vmss_msi_id
  tenant_id = var.azure_tenant_id
  use_msi   = true
}

provider "azapi" {
  client_id = var.vmss_msi_id
  tenant_id = var.azure_tenant_id
  use_msi   = true
}
