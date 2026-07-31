locals {
  porter_yaml   = yamldecode(file("${path.module}/vm_options.yaml"))
  image_details = local.porter_yaml["vm_options"]["image_options"]

  selected_image             = local.image_details[var.os_image]
  selected_image_source_refs = lookup(local.selected_image, "source_image_reference", null) == null ? [] : [local.selected_image.source_image_reference]
  selected_image_source_id   = lookup(local.selected_image, "source_image_name", null) == null ? null : "${var.image_gallery_id}/images/${local.selected_image.source_image_name}"
  secure_boot_enabled        = lookup(local.selected_image, "secure_boot_enabled", false)
  vtpm_enabled               = lookup(local.selected_image, "vtpm_enabled", false)
}
