variable "tre_id" {
  type = string
}
variable "tre_resource_id" {
  type = string
}
variable "azure_tenant_id" {
  type = string
}
variable "azure_subscription_id" {
  type = string
}
variable "azure_location" {
  type = string
}
variable "core_resource_group_name" {
  type = string
}
variable "core_vnet_name" {
  type = string
}
variable "core_keyvault_name" {
  type = string
}
variable "api_client_id" {
  type = string
}
variable "ui_client_id" {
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
variable "airlock_processor_storage_account_name" {
  type = string
}
variable "workspace_owner_object_id" {
  type = string
}
variable "address_spaces" {
  type = list(string)
}
variable "shared_storage_quota" {
  type = number
}
variable "create_aad_groups" {
  type = bool
}
variable "aad_redirect_uris" {
  type = list(object({
    name  = string
    value = string
  }))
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
