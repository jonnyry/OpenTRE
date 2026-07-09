locals {
  version = replace(replace(replace(data.local_file.airlock_processor_version.content, "__version__ = \"", ""), "\"", ""), "\n", "")

  opentre_no_hyphens = lower(replace(var.opentreid, "-", ""))

  import_external_storage_name    = "saairlimpext${local.opentre_no_hyphens}"
  import_in_progress_storage_name = "saairlimpinprog${local.opentre_no_hyphens}"
  import_rejected_storage_name    = "saairlimprej${local.opentre_no_hyphens}"
  import_blocked_storage_name     = "saairlimpblock${local.opentre_no_hyphens}"
  export_approved_storage_name    = "saairlexpappr${local.opentre_no_hyphens}"

  import_inprogress_sys_topic_name = "evgt-airlock-import-in-progress-${var.opentreid}"
  import_rejected_sys_topic_name   = "evgt-airlock-import-rejected-${var.opentreid}"
  import_blocked_sys_topic_name    = "evgt-airlock-import-blocked-${var.opentreid}"
  export_approved_sys_topic_name   = "evgt-airlock-export-approved-${var.opentreid}"

  step_result_topic_name    = "evgt-airlock-step-result-${var.opentreid}"
  status_changed_topic_name = "evgt-airlock-status-changed-${var.opentreid}"
  notification_topic_name   = "evgt-airlock-notification-${var.opentreid}"
  data_deletion_topic_name  = "evgt-airlock-data-deletion-${var.opentreid}"
  scan_result_topic_name    = "evgt-airlock-scan-result-${var.opentreid}"

  step_result_queue_name    = "airlock-step-result"
  status_changed_queue_name = "airlock-status-changed"
  scan_result_queue_name    = "airlock-scan-result"
  data_deletion_queue_name  = "airlock-data-deletion"
  blob_created_topic_name   = "airlock-blob-created"

  blob_created_al_processor_subscription_name = "airlock-blob-created-airlock-processor"

  step_result_eventgrid_subscription_name       = "evgs-airlock-update-status"
  status_changed_eventgrid_subscription_name    = "evgs-airlock-status-changed"
  data_deletion_eventgrid_subscription_name     = "evgs-airlock-data-deletion"
  scan_result_eventgrid_subscription_name       = "evgs-airlock-scan-result"
  import_inprogress_eventgrid_subscription_name = "evgs-airlock-import-in-progress-blob-created"
  import_rejected_eventgrid_subscription_name   = "evgs-airlock-import-rejected-blob-created"
  import_blocked_eventgrid_subscription_name    = "evgs-airlock-import-blocked-blob-created"
  export_approved_eventgrid_subscription_name   = "evgs-airlock-export-approved-blob-created"

  airlock_function_app_name = "func-airlock-processor-${var.opentreid}"
  airlock_function_sa_name  = lower(replace("stairlockp${var.opentreid}", "-", ""))

  servicebus_connection              = "SERVICEBUS_CONNECTION"
  step_result_eventgrid_connection   = "EVENT_GRID_STEP_RESULT_CONNECTION"
  data_deletion_eventgrid_connection = "EVENT_GRID_DATA_DELETION_CONNECTION"
}
