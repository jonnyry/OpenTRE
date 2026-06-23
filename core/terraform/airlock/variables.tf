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
variable "airlock_app_service_plan_sku" {
  type = string
}
variable "acr_id" {
  type = string
}
variable "acr_url" {
  type = string
}
variable "servicebus_namespace_id" {
  type = string
}
variable "servicebus_fqdn" {
  type = string
}
variable "airlock_processor_subnet_id" {
  type = string
}
variable "airlock_events_subnet_id" {
  type = string
}
variable "airlock_storage_subnet_id" {
  type = string
}
variable "blob_core_dns_zone_id" {
  type = string
}
variable "file_core_dns_zone_id" {
  type = string
}
variable "queue_core_dns_zone_id" {
  type = string
}
variable "table_core_dns_zone_id" {
  type = string
}
variable "eventgrid_dns_zone_id" {
  type = string
}
variable "enable_malware_scanning" {
  type = bool
}
variable "log_analytics_workspace_id" {
  type = string
}
variable "applicationinsights_connection_string" {
  type = string
}
variable "airlock_processor_image_repository" {
  type = string
}