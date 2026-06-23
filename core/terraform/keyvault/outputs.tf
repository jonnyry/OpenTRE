output "key_vault_id" {
  value = azurerm_key_vault.kv.id
}
output "key_vault_uri" {
  value = azurerm_key_vault.kv.vault_uri
}
output "api_client_id_kv_secret_name" {
  value = azurerm_key_vault_secret.api_client_id.name
}
output "api_client_id_kv_secret_version" {
  value = azurerm_key_vault_secret.api_client_id.version
}
output "api_client_secret_kv_secret_name" {
  value = azurerm_key_vault_secret.api_client_secret.name
}
output "api_client_secret_kv_secret_version" {
  value = azurerm_key_vault_secret.api_client_secret.version
}
