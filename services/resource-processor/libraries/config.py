import os
from dataclasses import dataclass
from typing import Any

from _version import __version__
from azure.identity import ManagedIdentityCredential
from azure.keyvault.secrets import SecretClient

POSTGRES_PORT = 5432

@dataclass(frozen=True)
class LogConfig:
    logging_level: str
    application_insights_connection_string: str | None
    otel_resource_attributes: str | None
    otel_experimental_resource_detectors: str | None

@dataclass(frozen=True)
class AppConfig:
    # required for operation of the resource processor
    resource_processor_version: str
    vmss_msi_id: str
    number_processes: int
    key_vault_url: str
    registry_server: str
    postgres_fqdn: str
    postgres_port: int
    postgres_db_name: str
    postgres_user: str
    postgres_schema_version: str

    # required for template parameter building
    template_params: dict[str, Any]


def get_log_config() -> LogConfig:
    return LogConfig(
        logging_level                           = os.getenv("LOGGING_LEVEL", "INFO"),
        application_insights_connection_string  = os.getenv("APPLICATIONINSIGHTS_CONNECTION_STRING", None),
        otel_resource_attributes                = os.getenv("OTEL_RESOURCE_ATTRIBUTES", None),
        otel_experimental_resource_detectors    = os.getenv("OTEL_EXPERIMENTAL_RESOURCE_DETECTORS", None)
    )


def get_app_config() -> AppConfig:
    vmss_msi_id   = _get_env_var("VMSS_MSI_ID")
    key_vault_url = _get_env_var("KEY_VAULT_URL")

    _, _ = _fetch_aad_credentials_from_kv(vmss_msi_id, key_vault_url)

    return AppConfig(
        resource_processor_version      = __version__,
        vmss_msi_id                     = vmss_msi_id,
        number_processes                = try_int(_get_env_var("NUMBER_PROCESSES"), 1),
        key_vault_url                   = key_vault_url,
        registry_server                 = _get_env_var("REGISTRY_SERVER"),
        postgres_fqdn                   = _get_env_var("POSTGRES_FQDN"),
        postgres_port                   = POSTGRES_PORT,
        postgres_db_name                = _get_env_var("OPENTRE_QUEUE_DB_NAME"),
        postgres_user                   = _get_env_var("POSTGRES_USER"),
        postgres_schema_version         = _get_env_var("OPENTRE_QUEUE_DB_SCHEMA_VERSION"),

        template_params = {
            "tre_id":                                          _get_env_var("TRE_ID"),
            "azure_tenant_id":                                 _get_env_var("AZURE_TENANT_ID"),
            "azure_subscription_id":                           _get_env_var("AZURE_SUBSCRIPTION_ID"),
            "azure_location":                                  _get_env_var("AZURE_LOCATION"),
            "core_resource_group_name":                        _get_env_var("CORE_RESOURCE_GROUP_NAME"),
            "core_vnet_name":                                  _get_env_var("CORE_VNET_NAME"),
            "core_keyvault_name":                              _get_env_var("CORE_KEYVAULT_NAME"),
            "core_storage_account_name":                       _get_env_var("CORE_STORAGE_ACCOUNT_NAME"),
            "core_log_analytics_workspace_name":               _get_env_var("CORE_LOG_ANALYTICS_WORKSPACE_NAME"),
            "mgmt_resource_group_name":                        _get_env_var("MGMT_RESOURCE_GROUP_NAME"),
            "mgmt_storage_account_name":                       _get_env_var("MGMT_STORAGE_ACCOUNT_NAME"),
            "mgmt_tfstate_container_name":                     _get_env_var("MGMT_TFSTATE_CONTAINER_NAME"),
            "acr_name":                                        _get_env_var("ACR_NAME"),
            "vmss_msi_id":                                     _get_env_var("VMSS_MSI_ID"),
            "api_client_id":                                   _get_env_var("API_CLIENT_ID"),
            "ui_client_id":                                    _get_env_var("UI_CLIENT_ID"),
            "id_vmss_name":                                    _get_env_var("ID_VMSS_NAME"),
            "auto_grant_workspace_consent":                    _get_env_var("AUTO_GRANT_WORKSPACE_CONSENT"),
            "enable_airlock_malware_scanning":                 _get_env_var("ENABLE_AIRLOCK_MALWARE_SCANNING"),
            "airlock_malware_scan_result_topic_name":          _get_env_var("AIRLOCK_MALWARE_SCAN_RESULT_TOPIC_NAME"),
            "airlock_import_in_progress_storage_account_name": _get_env_var("AIRLOCK_IMPORT_IN_PROGRESS_STORAGE_ACCOUNT_NAME"),
            "airlock_processor_storage_account_name":          _get_env_var("AIRLOCK_PROCESSOR_STORAGE_ACCOUNT_NAME"),
            "firewall_policy_id":                              _get_env_var("FIREWALL_POLICY_ID")
        }
    )


def _get_env_var(key: str) -> str:
    try:
        return os.environ[key]
    except KeyError as e:
        raise KeyError(f"Environment variable {key} is not set") from e

def _fetch_aad_credentials_from_kv(vmss_msi_id: str, key_vault_url: str) -> tuple[str, str]:
    credential = ManagedIdentityCredential(client_id=vmss_msi_id)
    with SecretClient(vault_url=key_vault_url, credential=credential) as kv:
        application_admin_client_id     = _require_secret(kv, "application-admin-client-id")
        application_admin_client_secret = _require_secret(kv, "application-admin-client-secret")
    return application_admin_client_id, application_admin_client_secret


def _require_secret(kv: SecretClient, name: str) -> str:
    value = kv.get_secret(name).value
    if value is None:
        raise ValueError(f"Key Vault secret '{name}' has no value")
    return value


def try_int(value: str | None, default: int) -> int:
    if value is None:
        return default
    try:
        return int(value)
    except ValueError:
        return default
