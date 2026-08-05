locals {
  app_gateway_public_ip_name = "pip-agw-${var.tre_id}"

  scripts_dir = "${path.module}/../scripts"

  template_definition             = yamldecode(file("${path.module}/../template.yaml"))
  nexus_image_tag                 = local.template_definition.docker.build.runtime_image.import.tag
  nexus_allowed_fqdns_list        = distinct([for line in split("\n", file("${local.scripts_dir}/fqdns/allowed-fqdns-nexus.txt")) : trimspace(line) if trimspace(line) != ""])
  workspace_vm_allowed_fqdns_list = distinct([for line in split("\n", file("${local.scripts_dir}/fqdns/allowed-fqdns-workspace-vm.txt")) : trimspace(line) if trimspace(line) != ""])

  configure_nexus_repos_content = templatefile("${path.module}/../scripts/configure_nexus_repos_wrapper.sh", {
    VAULT_NAME      = data.azurerm_key_vault.kv.name
    ACR_NAME        = data.azurerm_container_registry.mgmt_acr.name
    NEXUS_IMAGE_TAG = local.nexus_image_tag
    MSI_ID          = azurerm_user_assigned_identity.nexus_msi.client_id
    REPO_CONFIG_FILES = {
      "almalinux_proxy_conf.json"          = base64encode(file("${local.scripts_dir}/nexus_repos_config/almalinux_proxy_conf.json"))
      "conda_mirror_proxy_conf.json"       = base64encode(file("${local.scripts_dir}/nexus_repos_config/conda_mirror_proxy_conf.json"))
      "conda_proxy_conf.json"              = base64encode(file("${local.scripts_dir}/nexus_repos_config/conda_proxy_conf.json"))
      "cran_proxy_conf.json"               = base64encode(file("${local.scripts_dir}/nexus_repos_config/cran_proxy_conf.json"))
      "docker_gpg_proxy_conf.json"         = base64encode(file("${local.scripts_dir}/nexus_repos_config/docker_gpg_proxy_conf.json"))
      "docker_hub_proxy_conf.json"         = base64encode(file("${local.scripts_dir}/nexus_repos_config/docker_hub_proxy_conf.json"))
      "docker_proxy_conf.json"             = base64encode(file("${local.scripts_dir}/nexus_repos_config/docker_proxy_conf.json"))
      "fedoraproject_proxy_conf.json"      = base64encode(file("${local.scripts_dir}/nexus_repos_config/fedoraproject_proxy_conf.json"))
      "microsoft_apt_proxy_conf.json"      = base64encode(file("${local.scripts_dir}/nexus_repos_config/microsoft_apt_proxy_conf.json"))
      "microsoft_download_conf.json"       = base64encode(file("${local.scripts_dir}/nexus_repos_config/microsoft_download_conf.json"))
      "microsoft_keys_proxy_conf.json"     = base64encode(file("${local.scripts_dir}/nexus_repos_config/microsoft_keys_proxy_conf.json"))
      "microsoft_yumrepos_proxy_conf.json" = base64encode(file("${local.scripts_dir}/nexus_repos_config/microsoft_yumrepos_proxy_conf.json"))
      "pypi_proxy_conf.json"               = base64encode(file("${local.scripts_dir}/nexus_repos_config/pypi_proxy_conf.json"))
      "r_studio_download_conf.json"        = base64encode(file("${local.scripts_dir}/nexus_repos_config/r_studio_download_conf.json"))
      "ubuntu_proxy_conf.json"             = base64encode(file("${local.scripts_dir}/nexus_repos_config/ubuntu_proxy_conf.json"))
      "ubuntu_security_proxy_conf.json"    = base64encode(file("${local.scripts_dir}/nexus_repos_config/ubuntu_security_proxy_conf.json"))
      "vscode_extensions_proxy_conf.json"  = base64encode(file("${local.scripts_dir}/nexus_repos_config/vscode_extensions_proxy_conf.json"))
    }
    REALMS_CONFIG    = base64encode(file("${local.scripts_dir}/nexus_realms_config.json"))
    CONFIGURE_SCRIPT = base64encode(file("${local.scripts_dir}/configure_nexus_repos.sh"))
    DEPLOY_SCRIPT    = base64encode(file("${local.scripts_dir}/deploy_nexus_container.sh"))
  })
}
