locals {
  aad_group_name_owners           = "${var.workspace_resource_name_suffix} Workspace Owners"
  aad_group_name_researchers      = "${var.workspace_resource_name_suffix} Workspace Researchers"
  aad_group_name_airlock_managers = "${var.workspace_resource_name_suffix} Airlock Managers"
}
