variable "azure_tenant_id" {
  type = string
}
variable "azure_subscription_id" {
  type = string
}
variable "location" {
  type = string
}
variable "core_resource_group_name" {
  type = string
}
variable "ws_resource_group_name" {
  type = string
}
variable "short_workspace_id" {
  type = string
}
variable "api_msi_name" {
  type = string
}
variable "airlock_msi_name" {
  type = string
}
variable "airlock_processor_storage_account_name" {
  type = string
}
variable "workspace_resource_name_suffix" {
  type = string
}
variable "services_subnet_id" {
  type = string
}
variable "airlock_processor_subnet_id" {
  type = string
}
variable "enable_airlock_malware_scanning" {
  type = bool
}
variable "airlock_malware_scan_result_topic_name" {
  type = string
}
variable "blob_created_topic_name" {
  type = string
}

