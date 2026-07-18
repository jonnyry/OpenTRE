variable "opentreid" {
  type = string
}
variable "location" {
  type = string
}
variable "resource_group_name" {
  type = string
}
variable "subscription_id" {
  type = string
}
variable "tenant_id" {
  type = string
}
variable "rp_identity_name" {
  type = string
}
variable "resource_processor_subnet_id" {
  type = string
}
variable "acr_id" {
  type = string
}
variable "acr_name" {
  type = string
}
variable "resource_processor_image_repository" {
  type = string
}
variable "acr_login_server" {
  type = string
}
variable "postgres_fqdn" {
  type = string
}
variable "opentre_queue_db_name" {
  type = string
}
variable "opentre_queue_db_schema_version" {
  type = string
}
variable "service_bus_namespace_id" {
  type = string
}
variable "service_bus_namespace_fqdn" {
  type = string
}
variable "service_bus_workspace_queue_name" {
  type = string
}
variable "service_bus_deployment_status_update_queue_name" {
  type = string
}
variable "mgmt_resource_group_name" {
  type = string
}
variable "mgmt_storage_account_id" {
  type = string
}
variable "mgmt_storage_account_name" {
  type = string
}
variable "mgmt_tfstate_container_name" {
  type = string
}
variable "app_insights_connection_string" {
  type = string
}
variable "key_vault_id" {
  type = string
}
variable "key_vault_name" {
  type = string
}
variable "key_vault_url" {
  type = string
}
variable "log_analytics_workspace_name" {
  type = string
}
variable "api_client_id" {
  type = string
}
variable "ui_client_id" {
  type = string
}
variable "resource_processor_number_processes_per_instance" {
  type = string
}
variable "resource_processor_vmss_sku" {
  type = string
}
variable "logging_level" {
  type = string
}
variable "rp_bundle_values" {
  type = map(string)
}
variable "auto_grant_workspace_consent" {
  type = bool
}
variable "enable_airlock_malware_scanning" {
  type = bool
}
variable "airlock_malware_scan_result_topic_name" {
  type = string
}
variable "airlock_import_in_progress_storage_account_name" {
  type = string
}
variable "firewall_policy_id" {
  type = string
}
