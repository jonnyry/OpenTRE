resource "azurerm_storage_queue" "step_result" {
  name               = local.step_result_queue_name
  storage_account_id = azurerm_storage_account.sa_airlock_processor_func_app.id
}

resource "azurerm_storage_queue" "status_changed" {
  name               = local.status_changed_queue_name
  storage_account_id = azurerm_storage_account.sa_airlock_processor_func_app.id
}

resource "azurerm_storage_queue" "scan_result" {
  name               = local.scan_result_queue_name
  storage_account_id = azurerm_storage_account.sa_airlock_processor_func_app.id
}

resource "azurerm_storage_queue" "data_deletion" {
  name               = local.data_deletion_queue_name
  storage_account_id = azurerm_storage_account.sa_airlock_processor_func_app.id
}

resource "azurerm_storage_queue" "blob_created" {
  name               = local.blob_created_topic_name
  storage_account_id = azurerm_storage_account.sa_airlock_processor_func_app.id
}
