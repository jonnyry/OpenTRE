terraform {
  required_version = "1.12.5"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 4.81.0"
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
  }
}
