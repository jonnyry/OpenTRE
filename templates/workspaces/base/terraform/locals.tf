locals {
  short_workspace_id             = substr(var.tre_resource_id, -4, -1)
  workspace_resource_name_suffix = "${var.tre_id}-ws-${local.short_workspace_id}"
  resource_group_name            = "rg-${local.workspace_resource_name_suffix}"

  // should these be passed in as variables?
  core_vnet_name                                 = "vnet-${var.tre_id}"
  core_route_table_name                          = "rt-${var.tre_id}"
  core_app_gw_pip_name                           = "pip-agw-${var.tre_id}"
  core_dns_policy_name                           = "dnspol-${var.tre_id}"
  api_msi_name                                   = "id-api-${var.tre_id}"
  vmss_msi_name                                  = "id-vmss-${var.tre_id}"
  airlock_msi_name                               = "id-airlock-${var.tre_id}"
  airlock_processor_storage_account_name         = lower(replace("stairlockp${var.tre_id}", "-", ""))
  blob_created_topic_name                        = "airlock-blob-created"
  airlock_malware_scan_result_topic_name         = var.airlock_malware_scan_result_topic_name
  kv_secret_name_application_admin_client_id     = "application-admin-client-id"
  kv_secret_name_application_admin_client_secret = "application-admin-client-secret"
}
