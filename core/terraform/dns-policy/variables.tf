variable "opentreid" {
  type = string
}
variable "location" {
  type = string
}
variable "resource_group_id" {
  type = string
}
variable "allowed_dns" {
  type = list(string)
}
variable "core_vnet_id" {
  type = string
}
variable "log_analytics_workspace_id" {
  type = string
}
