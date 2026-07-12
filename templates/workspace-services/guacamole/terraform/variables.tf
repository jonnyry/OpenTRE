variable "tre_id" {
  type = string
}
variable "tre_resource_id" {
  type = string
}
variable "workspace_id" {
  type = string
}
variable "mgmt_resource_group_name" {
  type = string
}
variable "mgmt_acr_name" {
  type = string
}
variable "aad_authority_url" {
  type = string
}
variable "guacamole_image_name" {
  type = string
}
variable "guacamole_image_tag" {
  type = string
}
variable "guac_disable_copy" {
  type = bool
}
variable "guac_disable_paste" {
  type = bool
}
variable "guac_enable_drive" {
  type = bool
}
variable "guac_drive_name" {
  type = string
}
variable "guac_drive_path" {
  type = string
}
variable "guac_disable_download" {
  type = bool
}
variable "guac_disable_upload" {
  type = bool
}
variable "guac_server_keyboard_layout" {
  type = string
}
variable "is_exposed_externally" {
  type = bool
}
