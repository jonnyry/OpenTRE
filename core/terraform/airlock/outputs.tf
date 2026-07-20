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
output "event_grid_status_changed_topic_endpoint" {
  value = azurerm_eventgrid_topic.status_changed.endpoint
}
output "event_grid_airlock_notification_topic_endpoint" {
  value = azurerm_eventgrid_topic.airlock_notification.endpoint
}
output "airlock_processor_storage_account_name" {
  value = azurerm_storage_account.sa_airlock_processor_func_app.name
}
output "airlock_processor_storage_account_id" {
  value = azurerm_storage_account.sa_airlock_processor_func_app.id
}
output "airlock_step_result_queue_name" {
  value = local.step_result_queue_name
}
output "event_grid_status_changed_topic_resource_id" {
  value = azurerm_eventgrid_topic.status_changed.id
}
output "event_grid_airlock_notification_topic_resource_id" {
  value = azurerm_eventgrid_topic.airlock_notification.id
}
output "airlock_malware_scan_result_topic_name" {
  value = local.scan_result_topic_name
}
output "airlock_import_in_progress_storage_account_name" {
  value = local.import_in_progress_storage_name
}
