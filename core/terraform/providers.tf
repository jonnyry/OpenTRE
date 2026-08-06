terraform {
  required_version = "1.12.5"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 4.81.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "= 3.9.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "= 2.9.0"
    }
    http = {
      source  = "hashicorp/http"
      version = "= 3.6.0"
    }
    azapi = {
      source  = "azure/azapi"
      version = "= 2.11.0"
    }
    cloudinit = {
      source  = "hashicorp/cloudinit"
      version = "= 2.4.0"
    }
  }
}

provider "azurerm" {
  tenant_id                       = var.azure_tenant_id
  subscription_id                 = var.azure_subscription_id
  storage_use_azuread             = true
  resource_provider_registrations = "none"

  features {
    enhanced_validation {
      resource_providers = false
      locations          = false
    }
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
    log_analytics_workspace {
      permanently_delete_on_destroy = true
    }
  }
}

provider "azapi" {
  tenant_id                  = var.azure_tenant_id
  subscription_id            = var.azure_subscription_id
  skip_provider_registration = true
}
