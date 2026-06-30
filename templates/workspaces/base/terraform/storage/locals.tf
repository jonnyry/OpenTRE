locals {
  storage_name        = lower(replace("stg${substr(var.workspace_resource_name_suffix, -8, -1)}", "-", ""))
  shared_storage_name = "vm-shared-storage"
}
