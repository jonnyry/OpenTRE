terraform {
  required_version = "1.12.2"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 4.78.0"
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
      version = "= 2.10.0"
    }
    # tflint-ignore: terraform_unused_required_providers
    cloudinit = {
      source  = "hashicorp/cloudinit"
      version = "= 2.4.0"
    }
  }
}

provider "azurerm" {
  subscription_id                 = var.azure_subscription_id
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
  }

  enhanced_validation {
    resource_providers = false
    locations          = false
  }
}