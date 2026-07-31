variable "location" {
  type = string
}
variable "ws_resource_group_name" {
  type = string
}
variable "core_resource_group_name" {
  type = string
}
variable "core_resource_group_id" {
  type = string
}
variable "workspace_resource_name_suffix" {
  type = string
}
variable "core_vnet_name" {
  type = string
}
variable "core_route_table_name" {
  type = string
}
variable "core_app_gw_pip_name" {
  type = string
}
variable "core_dns_policy_name" {
  type = string
}
variable "address_spaces" {
  type = list(string)
}
variable "enable_dns_policy" {
  type = bool
}
