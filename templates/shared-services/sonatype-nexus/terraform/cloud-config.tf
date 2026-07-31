data "cloudinit_config" "nexus_config" {
  gzip          = true
  base64_encode = true

  part {
    merge_type   = "list(append)+dict(no_replace,recurse_list)+str()"
    content_type = "text/cloud-config"
    content = templatefile("${path.module}/cloud-config.yaml", {
      NEXUS_ADMIN_PASSWORD = random_password.nexus_admin_password.result
      MSI_ID               = azurerm_user_assigned_identity.nexus_msi.client_id
      ACR_NAME             = data.azurerm_container_registry.mgmt_acr.name
      NEXUS_IMAGE_TAG      = local.nexus_image_tag
    })

  }

  part {
    content_type = "text/cloud-config"
    merge_type   = "list(append)+dict(no_replace,recurse_list)+str()"
    content = jsonencode({
      write_files = concat(
        [
          {
            content     = file("${path.module}/../scripts/configure_nexus_repos.sh")
            path        = "/etc/nexus-data/scripts/configure_nexus_repos.sh"
            permissions = "0744"
          },
          {
            content     = file("${path.module}/../scripts/nexus_realms_config.json")
            path        = "/etc/nexus-data/scripts/nexus_realms_config.json"
            permissions = "0744"
          },
          {
            content = templatefile("${path.module}/../scripts/configure_nexus_ssl.sh", {
              MSI_ID        = azurerm_user_assigned_identity.nexus_msi.id
              VAULT_NAME    = data.azurerm_key_vault.kv.name
              SSL_CERT_NAME = data.azurerm_key_vault_certificate.nexus_cert.name
            })
            path        = "/etc/cron.daily/configure_nexus_ssl"
            permissions = "0755"
          },
          {
            content     = "nexus.skipDefaultRepositories=true\n"
            path        = "/etc/nexus-data/etc/nexus.properties"
            permissions = "0755"
          },
          {
            content     = file("${path.module}/../scripts/reset_nexus_password.sh")
            path        = "/etc/nexus-data/scripts/reset_nexus_password.sh"
            permissions = "0744"
          },
          {
            content     = file("${path.module}/../scripts/deploy_nexus_container.sh")
            path        = "/etc/nexus-data/scripts/deploy_nexus_container.sh"
            permissions = "0744"
          },
        ],
        [
          for file in fileset("${path.module}/../scripts/nexus_repos_config", "*") : {
            content     = file("${path.module}/../scripts/nexus_repos_config/${file}")
            path        = "/etc/nexus-data/scripts/nexus_repos_config/${file}"
            permissions = "0744"
          }
        ]
      )
    })
  }
}
