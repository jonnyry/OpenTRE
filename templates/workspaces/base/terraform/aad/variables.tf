variable "core_resource_group_name" {
  type = string
}
variable "ws_resource_group_id" {
  type = string
}
variable "workspace_resource_name_suffix" {
  type = string
}
variable "workspace_owner_object_id" {
  type = string
}
variable "api_client_id" {
  type = string
}
variable "ui_client_id" {
  type = string
}
variable "aad_redirect_uris" {
  type = list(object({
    name  = string
    value = string
  }))
}
variable "create_aad_groups" {
  type = string
}
variable "auto_grant_workspace_consent" {
  type = bool
}
variable "api_msi_name" {
  type = string
}
