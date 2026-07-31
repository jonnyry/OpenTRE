data "azurerm_resource_group" "core" {
  name = var.core_resource_group_name
}

data "azurerm_key_vault" "core" {
  name                = var.core_keyvault_name
  resource_group_name = var.core_resource_group_name
}

ephemeral "azurerm_key_vault_secret" "application_admin_client_id" {
  name         = local.kv_secret_name_application_admin_client_id
  key_vault_id = data.azurerm_key_vault.core.id
}

ephemeral "azurerm_key_vault_secret" "application_admin_client_secret" {
  name         = local.kv_secret_name_application_admin_client_secret
  key_vault_id = data.azurerm_key_vault.core.id
}
