resource "azurerm_eventgrid_event_subscription" "step_result" {
  name  = local.step_result_eventgrid_subscription_name
  scope = azurerm_eventgrid_topic.step_result.id

  storage_queue_endpoint {
    storage_account_id = azurerm_storage_account.sa_airlock_processor_func_app.id
    queue_name         = local.step_result_queue_name
  }

  delivery_identity {
    type = "SystemAssigned"
  }

  depends_on = [
    azurerm_eventgrid_topic.step_result,
    azurerm_role_assignment.storage_queue_sender_step_result,
    azurerm_storage_queue.step_result
  ]
}

resource "azurerm_eventgrid_event_subscription" "status_changed" {
  name  = local.status_changed_eventgrid_subscription_name
  scope = azurerm_eventgrid_topic.status_changed.id

  storage_queue_endpoint {
    storage_account_id = azurerm_storage_account.sa_airlock_processor_func_app.id
    queue_name         = local.status_changed_queue_name
  }

  delivery_identity {
    type = "SystemAssigned"
  }

  depends_on = [
    azurerm_eventgrid_topic.status_changed,
    azurerm_role_assignment.storage_queue_sender_status_changed,
    azurerm_storage_queue.status_changed
  ]
}

resource "azurerm_eventgrid_event_subscription" "data_deletion" {
  name  = local.data_deletion_eventgrid_subscription_name
  scope = azurerm_eventgrid_topic.data_deletion.id

  storage_queue_endpoint {
    storage_account_id = azurerm_storage_account.sa_airlock_processor_func_app.id
    queue_name         = local.data_deletion_queue_name
  }

  delivery_identity {
    type = "SystemAssigned"
  }

  depends_on = [
    azurerm_eventgrid_topic.data_deletion,
    azurerm_role_assignment.storage_queue_sender_data_deletion,
    azurerm_storage_queue.data_deletion
  ]
}

resource "azurerm_eventgrid_event_subscription" "scan_result" {
  name  = local.scan_result_eventgrid_subscription_name
  scope = azurerm_eventgrid_topic.scan_result.id

  storage_queue_endpoint {
    storage_account_id = azurerm_storage_account.sa_airlock_processor_func_app.id
    queue_name         = local.scan_result_queue_name
  }

  delivery_identity {
    type = "SystemAssigned"
  }

  lifecycle {
    enabled = var.enable_malware_scanning
  }

  depends_on = [
    azurerm_eventgrid_topic.scan_result,
    azurerm_role_assignment.storage_queue_sender_scan_result,
    azurerm_storage_queue.scan_result
  ]
}

resource "azurerm_eventgrid_event_subscription" "import_inprogress_blob_created" {
  name  = local.import_inprogress_eventgrid_subscription_name
  scope = azurerm_storage_account.sa_import_in_progress.id

  storage_queue_endpoint {
    storage_account_id = azurerm_storage_account.sa_airlock_processor_func_app.id
    queue_name         = local.blob_created_topic_name
  }

  delivery_identity {
    type = "SystemAssigned"
  }

  depends_on = [
    azurerm_eventgrid_system_topic.import_inprogress_blob_created,
    azurerm_role_assignment.storage_queue_sender_import_inprogress_blob_created,
    azurerm_storage_queue.blob_created
  ]
}

resource "azurerm_eventgrid_event_subscription" "import_rejected_blob_created" {
  name  = local.import_rejected_eventgrid_subscription_name
  scope = azurerm_storage_account.sa_import_rejected.id

  storage_queue_endpoint {
    storage_account_id = azurerm_storage_account.sa_airlock_processor_func_app.id
    queue_name         = local.blob_created_topic_name
  }

  delivery_identity {
    type = "SystemAssigned"
  }

  # Todo add Dead_letter

  depends_on = [
    azurerm_eventgrid_system_topic.import_rejected_blob_created,
    azurerm_role_assignment.storage_queue_sender_import_rejected_blob_created,
    azurerm_storage_queue.blob_created
  ]
}

resource "azurerm_eventgrid_event_subscription" "import_blocked_blob_created" {
  name  = local.import_blocked_eventgrid_subscription_name
  scope = azurerm_storage_account.sa_import_blocked.id

  storage_queue_endpoint {
    storage_account_id = azurerm_storage_account.sa_airlock_processor_func_app.id
    queue_name         = local.blob_created_topic_name
  }

  delivery_identity {
    type = "SystemAssigned"
  }

  # Todo add Dead_letter

  depends_on = [
    azurerm_eventgrid_system_topic.import_blocked_blob_created,
    azurerm_role_assignment.storage_queue_sender_import_blocked_blob_created,
    azurerm_storage_queue.blob_created
  ]
}

resource "azurerm_eventgrid_event_subscription" "export_approved_blob_created" {
  name  = local.export_approved_eventgrid_subscription_name
  scope = azurerm_storage_account.sa_export_approved.id

  storage_queue_endpoint {
    storage_account_id = azurerm_storage_account.sa_airlock_processor_func_app.id
    queue_name         = local.blob_created_topic_name
  }

  delivery_identity {
    type = "SystemAssigned"
  }

  depends_on = [
    azurerm_eventgrid_system_topic.export_approved_blob_created,
    azurerm_role_assignment.storage_queue_sender_export_approved_blob_created,
    azurerm_storage_queue.blob_created
  ]
}
