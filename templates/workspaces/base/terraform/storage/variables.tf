variable "subscription_id" {
  type = string
}
variable "azure_location" {
  type = string
}
variable "ws_resource_group_name" {
  type = string
}
variable "workspace_resource_name_suffix" {
  type = string
}
variable "services_subnet_id" {
  type = string
}
variable "blobcore_dns_zone_id" {
  type = string
}
variable "dfscore_dns_zone_id" {
  type = string
}
variable "filecore_dns_zone_id" {
  type = string
}
variable "shared_storage_quota" {
  type = number
}
variable "storage_account_redundancy" {
  type = string
}
variable "enable_backup" {
  type = bool
}
variable "backup_vault_name" {
  type = string
}
variable "fileshare_backup_policy_id" {
  type = string
}
