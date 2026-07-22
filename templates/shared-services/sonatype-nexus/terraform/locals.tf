locals {
  core_vnet_name             = "vnet-${var.tre_id}"
  app_gateway_public_ip_name = "pip-agw-${var.tre_id}"

  template_definition             = yamldecode(file("${path.module}/../template.yaml"))
  nexus_image_tag                 = local.template_definition.docker.build.runtime_image.import.tag
  nexus_allowed_fqdns_list        = distinct([for line in split("\n", file("${path.module}/fqdns/allowed-fqdns-nexus.txt")) : trimspace(line) if trimspace(line) != ""])
  workspace_vm_allowed_fqdns_list = distinct([for line in split("\n", file("${path.module}/fqdns/allowed-fqdns-workspace-vm.txt")) : trimspace(line) if trimspace(line) != ""])
}
