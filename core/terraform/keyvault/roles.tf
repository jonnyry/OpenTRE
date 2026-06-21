resource "azurerm_role_assignment" "keyvault_api_identity_role" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = var.api_identity_principal_id
}