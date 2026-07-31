locals {
  short_workspace_id             = substr(var.workspace_id, -4, -1)
  short_service_id               = substr(var.tre_resource_id, -4, -1)
  short_parent_id                = substr(var.parent_service_id, -4, -1)
  workspace_resource_name_suffix = "${var.tre_id}-ws-${local.short_workspace_id}"
  service_resource_name_suffix   = "${local.workspace_resource_name_suffix}-svc-${local.short_service_id}"

  vm_name                   = "linuxvm${local.short_service_id}"
  vm_nic_name               = "internal-nic-${local.service_resource_name_suffix}"
  ws_resource_group_name    = "rg-${var.tre_id}-ws-${local.short_workspace_id}"
  ws_vnet_name              = "vnet-${var.tre_id}-ws-${local.short_workspace_id}"
  ws_keyvault_name          = lower("kv-${substr(local.workspace_resource_name_suffix, -20, -1)}")
  ws_storage_name           = lower(replace("sa${substr(local.workspace_resource_name_suffix, -8, -1)}", "-", ""))
  ws_guacamole_service_name = "guacamole-${var.tre_id}-ws-${local.short_workspace_id}-svc-${local.short_parent_id}"
  core_app_gateway_pip_name = "pip-agw-${var.tre_id}"
  shared_storage_name       = "vm-shared-storage"

  kv_secret_name_application_admin_client_id     = "application-admin-client-id"
  kv_secret_name_application_admin_client_secret = "application-admin-client-secret"
  kv_secret_name_vm_password                     = "${local.vm_name}-admin-credentials"

  is_admin_username_empty = (var.admin_username == "")
  user_upn                = local.is_admin_username_empty ? data.azuread_user.user.user_principal_name : ""
  user_email              = local.is_admin_username_empty ? data.azuread_user.user.mail : ""
  is_external_user        = strcontains(local.user_upn, "#EXT#")
  has_email               = length(local.user_email) > 0

  derived_username = substr(
    local.is_external_user && local.has_email ?
    element(split("@", local.user_email), 0) :
    element(split("#EXT#", element(split("@", local.user_upn), 0)), 0), 0, 20
  )

  admin_username = (local.is_admin_username_empty ?
    local.derived_username :
    var.admin_username
  )

  nexus_proxy_url = "https://nexus-${data.azurerm_public_ip.core_app_gateway_ip.fqdn}"

  vm_options_yaml            = yamldecode(file("${path.module}/vm_options.yaml"))
  vm_sizes                   = local.vm_options_yaml["vm_options"]["vm_sizes"]
  image_options              = local.vm_options_yaml["vm_options"]["image_options"]
  selected_image             = local.image_options[var.os_image]
  selected_image_source_refs = lookup(local.selected_image, "source_image_reference", null) == null ? [] : [local.selected_image.source_image_reference]
  selected_image_source_id   = lookup(local.selected_image, "source_image_name", null) == null ? null : "${var.image_gallery_id}/images/${local.selected_image.source_image_name}"
  secure_boot_enabled        = lookup(local.selected_image, "secure_boot_enabled", false)
  vtpm_enabled               = lookup(local.selected_image, "vtpm_enabled", false)
  apt_sku                    = local.selected_image_source_refs[0]["apt_sku"]
}
