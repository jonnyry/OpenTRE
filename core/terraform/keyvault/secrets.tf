# resource "azurerm_key_vault_secret" "api_client_id" {
#   name         = "api-client-id"
#   value        = var.api_client_id
#   key_vault_id = azurerm_key_vault.kv.id
# }

# resource "azurerm_key_vault_secret" "api_client_secret" {
#   name         = "api-client-secret"
#   value        = var.api_client_secret
#   key_vault_id = azurerm_key_vault.kv.id
# }

# resource "azurerm_key_vault_secret" "auth_tenant_id" {
#   name         = "auth-tenant-id"
#   value        = var.aad_tenant_id
#   key_vault_id = azurerm_key_vault.kv.id
# }

# resource "azurerm_key_vault_secret" "application_admin_client_id" {
#   name         = "application-admin-client-id"
#   value        = var.application_admin_client_id
#   key_vault_id = azurerm_key_vault.kv.id
# }

# resource "azurerm_key_vault_secret" "application_admin_client_secret" {
#   name         = "application-admin-client-secret"
#   value        = var.application_admin_client_secret
#   key_vault_id = azurerm_key_vault.kv.id
# }
