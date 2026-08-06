terraform {
  required_version = "1.12.5"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "= 4.81.0"
    }
    azapi = {
      source  = "azure/azapi"
      version = "= 2.11.0"
    }
    azuread = {
      source  = "hashicorp/azuread"
      version = "= 3.9.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "= 3.9.0"
    }
    local = {
      source  = "hashicorp/local"
      version = "= 2.9.0"
    }
    cloudinit = {
      source  = "hashicorp/cloudinit"
      version = "= 2.4.0"
    }
  }
}
