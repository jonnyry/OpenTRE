data "cloudinit_config" "config" {
  gzip          = true
  base64_encode = true

  part {
    content_type = "text/x-shellscript"
    content = templatefile("${path.module}/../scripts/get_apt_keys.sh", {
      NEXUS_PROXY_URL = local.nexus_proxy_url
    })
  }

  part {
    content_type = "text/cloud-config"
    content = templatefile("${path.module}/../scripts/apt_sources_config.yml", {
      nexus_proxy_url = local.nexus_proxy_url
      apt_sku         = local.apt_sku
    })
  }

  part {
    content_type = "text/x-shellscript"
    content = templatefile("${path.module}/../scripts/pypi_sources_config.sh", {
      nexus_proxy_url = local.nexus_proxy_url
    })
  }

  part {
    content_type = "text/x-shellscript"
    content = templatefile("${path.module}/../scripts/vm_config.sh", {
      INSTALL_UI            = local.selected_image.install_ui ? 1 : 0
      SHARED_STORAGE_ACCESS = tobool(var.shared_storage_access) ? 1 : 0
      STORAGE_ACCOUNT_NAME  = data.azurerm_storage_account.ws_storage.name
      STORAGE_ACCOUNT_KEY   = data.azurerm_storage_account.ws_storage.primary_access_key
      HTTP_ENDPOINT         = data.azurerm_storage_account.ws_storage.primary_file_endpoint
      FILESHARE_NAME        = var.shared_storage_access ? local.shared_storage_name : ""
      NEXUS_PROXY_URL       = local.nexus_proxy_url
      CONDA_CONFIG          = local.selected_image.conda_config ? 1 : 0
      VM_USER               = local.admin_username
      APT_SKU               = replace(local.apt_sku, ".", "")
    })
  }
}
