
resource "azurerm_key_vault_secret" "aad_tenant_id" {
  name         = "auth-tenant-id"
  value        = var.azure_tenant_id
  key_vault_id = azurerm_key_vault.kv.id
  depends_on = [
    azurerm_role_assignment.keyvault_resourceprocessor_ws_role,
    terraform_data.wait_for_dns_vault
  ]
}

resource "azurerm_key_vault_secret" "client_id" {
  name         = "workspace-client-id"
  value        = var.workspace_client_id
  key_vault_id = azurerm_key_vault.kv.id

  depends_on = [
    azurerm_role_assignment.keyvault_resourceprocessor_ws_role,
    terraform_data.wait_for_dns_vault
  ]
}

resource "azurerm_key_vault_secret" "client_secret" {
  name         = "workspace-client-secret"
  value        = var.workspace_client_secret
  key_vault_id = azurerm_key_vault.kv.id

  depends_on = [
    azurerm_role_assignment.keyvault_resourceprocessor_ws_role,
    terraform_data.wait_for_dns_vault
  ]
}
