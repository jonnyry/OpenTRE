resource "azurerm_role_assignment" "storage_queue_sender_step_result" {
  scope                = azurerm_storage_account.sa_airlock_processor_func_app.id
  role_definition_name = "Storage Queue Data Message Sender"
  principal_id         = azurerm_eventgrid_topic.step_result.identity[0].principal_id

  depends_on = [
    azurerm_eventgrid_topic.step_result
  ]
}

resource "azurerm_role_assignment" "storage_queue_sender_status_changed" {
  scope                = azurerm_storage_account.sa_airlock_processor_func_app.id
  role_definition_name = "Storage Queue Data Message Sender"
  principal_id         = azurerm_eventgrid_topic.status_changed.identity[0].principal_id

  depends_on = [
    azurerm_eventgrid_topic.status_changed
  ]
}

resource "azurerm_role_assignment" "storage_queue_sender_data_deletion" {
  scope                = azurerm_storage_account.sa_airlock_processor_func_app.id
  role_definition_name = "Storage Queue Data Message Sender"
  principal_id         = azurerm_eventgrid_topic.data_deletion.identity[0].principal_id

  depends_on = [
    azurerm_eventgrid_topic.data_deletion
  ]
}

resource "azurerm_role_assignment" "storage_queue_sender_scan_result" {
  scope                = azurerm_storage_account.sa_airlock_processor_func_app.id
  role_definition_name = "Storage Queue Data Message Sender"
  principal_id         = azurerm_eventgrid_topic.scan_result.identity[0].principal_id

  lifecycle {
    enabled = var.enable_malware_scanning
  }

  depends_on = [
    azurerm_eventgrid_topic.scan_result
  ]
}

resource "azurerm_role_assignment" "storage_queue_sender_import_inprogress_blob_created" {
  scope                = azurerm_storage_account.sa_airlock_processor_func_app.id
  role_definition_name = "Storage Queue Data Message Sender"
  principal_id         = azurerm_eventgrid_system_topic.import_inprogress_blob_created.identity[0].principal_id

  depends_on = [
    azurerm_eventgrid_system_topic.import_inprogress_blob_created
  ]
}

resource "azurerm_role_assignment" "storage_queue_sender_import_rejected_blob_created" {
  scope                = azurerm_storage_account.sa_airlock_processor_func_app.id
  role_definition_name = "Storage Queue Data Message Sender"
  principal_id         = azurerm_eventgrid_system_topic.import_rejected_blob_created.identity[0].principal_id

  depends_on = [
    azurerm_eventgrid_system_topic.import_rejected_blob_created
  ]
}

resource "azurerm_role_assignment" "storage_queue_sender_import_blocked_blob_created" {
  scope                = azurerm_storage_account.sa_airlock_processor_func_app.id
  role_definition_name = "Storage Queue Data Message Sender"
  principal_id         = azurerm_eventgrid_system_topic.import_blocked_blob_created.identity[0].principal_id

  depends_on = [
    azurerm_eventgrid_system_topic.import_blocked_blob_created
  ]
}

resource "azurerm_role_assignment" "storage_queue_sender_export_approved_blob_created" {
  scope                = azurerm_storage_account.sa_airlock_processor_func_app.id
  role_definition_name = "Storage Queue Data Message Sender"
  principal_id         = azurerm_eventgrid_system_topic.export_approved_blob_created.identity[0].principal_id

  depends_on = [
    azurerm_eventgrid_system_topic.export_approved_blob_created
  ]
}
