provider "azurerm" {
  features {
    virtual_machine {
      skip_shutdown_and_force_delete = true
      delete_os_disk_on_deletion     = true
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
  }
  storage_use_azuread = true
}

provider "azuread" {
  client_id     = ephemeral.azurerm_key_vault_secret.application_admin_client_id.value
  client_secret = ephemeral.azurerm_key_vault_secret.application_admin_client_secret.value
  tenant_id     = var.azure_tenant_id
}
