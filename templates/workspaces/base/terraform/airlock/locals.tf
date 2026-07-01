locals {
  import_approved_sys_topic_name   = "evgt-airlock-import-approved-${var.workspace_resource_name_suffix}"
  export_inprogress_sys_topic_name = "evgt-airlock-export-inprog-${var.workspace_resource_name_suffix}"
  export_rejected_sys_topic_name   = "evgt-airlock-export-rejected-${var.workspace_resource_name_suffix}"
  export_blocked_sys_topic_name    = "evgt-airlock-export-blocked-${var.workspace_resource_name_suffix}"

  storage_account_suffix = lower(replace(substr(var.workspace_resource_name_suffix, -8, -1), "-", ""))

  import_approved_storage_name   = "saairlockimportappr${local.storage_account_suffix}"
  export_internal_storage_name   = "saairlockexportint${local.storage_account_suffix}"
  export_inprogress_storage_name = "saairlockexportip${local.storage_account_suffix}"
  export_rejected_storage_name   = "saairlockexportrej${local.storage_account_suffix}"
  export_blocked_storage_name    = "saairlockexportblocked${local.storage_account_suffix}"

  airlock_blob_data_contributor = [
    azurerm_storage_account.sa_import_approved.id,
    azurerm_storage_account.sa_export_internal.id,
    azurerm_storage_account.sa_export_inprogress.id,
    azurerm_storage_account.sa_export_rejected.id,
    azurerm_storage_account.sa_export_blocked.id
  ]

  api_sa_data_contributor = [
    azurerm_storage_account.sa_import_approved.id,
    azurerm_storage_account.sa_export_internal.id,
    azurerm_storage_account.sa_export_inprogress.id
  ]
}
