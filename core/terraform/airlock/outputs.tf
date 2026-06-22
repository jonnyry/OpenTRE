output "airlock_eventgrid_topic_status_changed_id" {
  value = azurerm_eventgrid_topic.status_changed.id
}

output "airlock_eventgrid_topic_airlock_notification_id" {
  value = azurerm_eventgrid_topic.airlock_notification.id
}

output "airlock_storage_account_import_external_id" {
  value = azurerm_storage_account.sa_import_external.id
}

output "airlock_storage_account_import_in_progress_id" {
  value = azurerm_storage_account.sa_import_in_progress.id
}

output "airlock_storage_account_export_approved_id" {
  value = azurerm_storage_account.sa_export_approved.id
}
