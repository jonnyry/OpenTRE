terraform {
  required_version = "1.12.2"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 4.77.0"
    }
    http = {
      source  = "hashicorp/http"
      version = "= 3.6.0"
    }
  }
}

provider "azurerm" {
  subscription_id                 = var.azure_subscription_id
  storage_use_azuread             = true
  resource_provider_registrations = "none"
  features {}
}
