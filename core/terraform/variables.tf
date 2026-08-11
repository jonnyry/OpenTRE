variable "opentreid" {
  type = string
}
variable "azure_tenant_id" {
  type = string
}
variable "azure_subscription_id" {
  type = string
}
variable "azure_location" {
  type = string
}
variable "mgmt_resource_group_name" {
  type = string
}
variable "mgmt_storage_account_name" {
  type = string
}
variable "mgmt_tfstate_container_name" {
  type = string
}
variable "acr_name" {
  type = string
}
variable "core_resource_group_name" {
  type = string
}
variable "core_keyvault_name" {
  type = string
}
variable "core_app_gateway_name" {
  type = string
}
variable "web_storage_account_name" {
  type = string
}
variable "postgres_server_name" {
  type = string
}
variable "opentre_db_name" {
  type = string
}
variable "opentre_db_schema_version" {
  type = string
}
variable "opentre_queue_db_name" {
  type = string
}
variable "opentre_queue_db_schema_version" {
  type = string
}
variable "tre_address_space" {
  type = string
}
variable "core_address_space" {
  type = string
}
variable "app_gateway_sku" {
  type = string
}
variable "firewall_sku" {
  type = string
}
variable "resource_processor_vmss_sku" {
  type = string
}
variable "core_app_service_plan_sku" {
  type = string
}
variable "airlock_app_service_plan_sku" {
  type = string
}
variable "postgres_sku" {
  type = string
}
variable "enable_airlock_malware_scanning" {
  type = bool
}
variable "deploy_bastion" {
  type = bool
}
variable "auto_grant_workspace_consent" {
  type = bool
}
variable "user_management_enabled" {
  type = bool
}
variable "api_identity_name" {
  type = string
}
variable "rp_identity_name" {
  type = string
}
variable "bastion_sku" {
  type = string
}
variable "api_client_id" {
  type = string
}
variable "api_client_secret" {
  type      = string
  sensitive = true
}
variable "ui_client_id" {
  type = string
}
variable "application_admin_client_id" {
  type = string
}
variable "application_admin_client_secret" {
  type      = string
  sensitive = true
}
variable "postgres_admin_group_object_id" {
  type = string
}
variable "postgres_admin_group_name" {
  type = string
}

# Service image versions, read from each service's _version.py by
# common/libraries/services.sh and injected by core/deploy-core.sh.
variable "api_version" {
  type = string
}
variable "airlock_processor_version" {
  type = string
}
variable "resource_processor_version" {
  type = string
}
