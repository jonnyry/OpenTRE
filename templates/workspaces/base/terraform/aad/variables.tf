variable "ws_resource_group_id" {
  type = string
}
variable "workspace_resource_name_suffix" {
  type = string
}
variable "workspace_owner_object_id" {
  type = string
}
variable "api_principal_id" {
  type = string
}
variable "core_api_client_id" {
  type = string
}
variable "ui_client_id" {
  type = string
}
variable "aad_redirect_uris" {
  type = string
}
variable "create_aad_groups" {
  type = string
}
variable "auto_grant_workspace_consent" {
  type = bool
}
