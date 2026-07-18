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
        # required for operation of the resource processor
        resource_processor_image_repository             = var.resource_processor_image_repository
        resource_processor_image_tag                    = local.resource_processor_version
        vmss_msi_id                                     = azurerm_user_assigned_identity.vmss_msi.client_id
        number_processes                                = var.resource_processor_number_processes_per_instance
        key_vault_url                                   = var.key_vault_url
        registry_server                                 = var.acr_login_server
        postgres_fqdn                                   = var.postgres_fqdn
        opentre_queue_db_name                           = var.opentre_queue_db_name
        opentre_queue_db_schema_version                 = var.opentre_queue_db_schema_version
        service_bus_fully_qualified_namespace           = var.service_bus_namespace_fqdn
        service_bus_resource_request_queue_name         = var.service_bus_workspace_queue_name
        service_bus_deployment_status_update_queue_name = var.service_bus_deployment_status_update_queue_name
        logging_level                                   = var.logging_level
        application_insights_connection_string          = var.app_insights_connection_string

        # additional variables used by templates
        tre_id                                          = var.opentreid
        azure_tenant_id                                 = var.tenant_id
        azure_subscription_id                           = var.subscription_id
        azure_location                                  = var.location
        core_resource_group_name                        = var.resource_group_name
        core_keyvault_name                              = var.key_vault_name
        core_log_analytics_workspace_name               = var.log_analytics_workspace_name
        mgmt_resource_group_name                        = var.mgmt_resource_group_name
        mgmt_storage_account_name                       = var.mgmt_storage_account_name
        mgmt_tfstate_container_name                     = var.mgmt_tfstate_container_name
        acr_name                                        = var.acr_name
        api_client_id                                   = var.api_client_id
        ui_client_id                                    = var.ui_client_id
        auto_grant_workspace_consent                    = var.auto_grant_workspace_consent
        enable_airlock_malware_scanning                 = var.enable_airlock_malware_scanning
        airlock_malware_scan_result_topic_name          = var.airlock_malware_scan_result_topic_name
        airlock_import_in_progress_storage_account_name = var.airlock_import_in_progress_storage_account_name
        firewall_policy_id                              = var.firewall_policy_id

        # rp bundle values (also used by templates)
        rp_bundle_values = local.rp_bundle_values_formatted
    })
  }
}
