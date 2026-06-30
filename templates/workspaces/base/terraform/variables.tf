variable "auth_tenant_id" {
  type = string
}
variable "auth_client_id" {
  type = string
}
variable "auth_client_secret" {
  type      = string
  sensitive = true
}
variable "tre_resource_id" {
  type = string
}
variable "tre_id" {
  type = string
}
variable "azure_location" {
  type = string
}
variable "azure_subscription_id" {
  type = string
}
variable "core_resource_group_name" {
  type = string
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
variable "core_api_client_id" {
  type = string
}
variable "ui_client_id" {
  type = string
}
variable "address_spaces" {
  type = string
}
variable "shared_storage_quota" {
  type = number
}
variable "create_aad_groups" {
  type = bool
}
variable "aad_redirect_uris" {
  type = string
}
variable "app_service_plan_sku" {
  type = string
}
variable "enable_airlock" {
  type = bool
}
variable "storage_account_redundancy" {
  type = string
}
variable "enable_backup" {
  type = bool
}
variable "enable_dns_policy" {
  type = bool
}
variable "workspace_owner_object_id" {
  type = string
}
