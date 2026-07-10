output "vault_name" {
  value = azurerm_recovery_services_vault.vault.name
}
output "vm_backup_policy_id" {
  value = azurerm_backup_policy_vm.vm_policy.id
}
output "fileshare_backup_policy_id" {
  value = azurerm_backup_policy_file_share.file_share_policy.id
}
