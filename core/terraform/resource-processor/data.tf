data "local_file" "version" {
  filename = "${path.root}/../../services/resource-processor/_version.py"
}

data "cloudinit_config" "config" {
  gzip          = true
  base64_encode = true

  part {
    content_type = "text/cloud-config"
    content = templatefile("${path.module}/cloud-config.yaml",
      {
        acr_login_server                                 = var.acr_login_server
        mgmt_tfstate_container_name                      = var.mgmt_tfstate_container_name
        mgmt_resource_group_name                         = var.mgmt_resource_group_name
        mgmt_storage_account_name                        = var.mgmt_storage_account_name
        service_bus_deployment_status_update_queue_name  = var.service_bus_deployment_status_update_queue_name
        service_bus_workspace_queue_name                 = var.service_bus_workspace_queue_name
        service_bus_namespace                            = var.service_bus_namespace_fqdn
        vmss_msi_id                                      = azurerm_user_assigned_identity.vmss_msi.client_id
        subscription_id                                  = var.subscription_id
        tenant_id                                        = var.tenant_id
        resource_processor_image_repository              = var.resource_processor_image_repository
        resource_processor_image_tag                     = local.resource_processor_version
        app_insights_connection_string                   = var.app_insights_connection_string
        resource_processor_number_processes_per_instance = var.resource_processor_number_processes_per_instance
        key_vault_name                                   = var.key_vault_name
        key_vault_url                                    = var.key_vault_url
        arm_environment                                  = "public"
        azure_environment                                = "AzureCloud"
        aad_authority_url                                = local.active_directory_endpoint
        microsoft_graph_fqdn                             = regex("(?:(?P<scheme>[^:/?#]+):)?(?://(?P<fqdn>[^/?#:]*))?", local.microsoft_graph_endpoint).fqdn
        logging_level                                    = var.logging_level
        rp_bundle_values                                 = local.rp_bundle_values_formatted
    })
  }
}
