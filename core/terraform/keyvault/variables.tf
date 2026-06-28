variable "opentreid" {
  type = string
}
variable "location" {
  type = string
}
variable "tenant_id" {
  type = string
}
variable "resource_group_name" {
  type = string
}
variable "core_keyvault_name" {
  type = string
}
variable "log_analytics_workspace_id" {
  type = string
}
variable "shared_subnet_id" {
  type = string
}
variable "vault_core_dns_zone_id" {
  type = string
}
variable "api_client_id" {
  type = string
}
variable "api_client_secret" {
  type = string
}
variable "application_admin_client_id" {
  type = string
}
variable "application_admin_client_secret" {
  type      = string
  sensitive = true
}
