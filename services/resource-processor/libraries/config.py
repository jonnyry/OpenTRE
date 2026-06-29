import os
from dataclasses import dataclass
from azure.identity import DefaultAzureCredential, ManagedIdentityCredential
from azure.keyvault.secrets import SecretClient
from _version import __version__


@dataclass(frozen=True)
class Config:
    resource_processor_version: str
    vm_msi_id: str | None
    number_processes: int
    service_bus_namespace: str
    resource_request_queue: str
    deployment_status_queue: str
    key_vault_url: str | None
    registry_server: str
    arm_client_id: str
    arm_client_secret: str
    arm_tenant_id: str
    aad_tenant_id: str | None
    application_admin_client_id: str | None
    application_admin_client_secret: str | None
    tfstate_container_name: str
    tfstate_resource_group_name: str
    tfstate_storage_account_name: str
    arm_environment: str
    azure_environment: str
    aad_authority_url: str
    microsoft_graph_fqdn: str
    arm_subscription_id: str


def get_config() -> Config:
    use_msi = os.environ.get("ARM_USE_MSI", "false").lower() == "true"
    vm_msi_id = os.environ.get("VM_MSI_ID")
    key_vault_url = os.environ.get("KEY_VAULT_URL", os.environ.get("KEYVAULT_URI"))

    if use_msi and key_vault_url:
        aad_tenant_id, application_admin_client_id, application_admin_client_secret = _fetch_aad_credentials_from_kv(vm_msi_id, key_vault_url)
    else:
        aad_tenant_id                   = os.environ["AAD_TENANT_ID"]
        application_admin_client_id     = os.environ["APPLICATION_ADMIN_CLIENT_ID"]
        application_admin_client_secret = os.environ["APPLICATION_ADMIN_CLIENT_SECRET"]

    return Config(
        resource_processor_version      = __version__,
        vm_msi_id                       = vm_msi_id,
        number_processes                = try_int(os.environ.get("NUMBER_PROCESSES", "1"), 1),
        service_bus_namespace           = os.environ["SERVICE_BUS_FULLY_QUALIFIED_NAMESPACE"],
        resource_request_queue          = os.environ["SERVICE_BUS_RESOURCE_REQUEST_QUEUE"],
        deployment_status_queue         = os.environ["SERVICE_BUS_DEPLOYMENT_STATUS_UPDATE_QUEUE"],
        key_vault_url                   = key_vault_url,
        registry_server                 = os.environ["REGISTRY_SERVER"],
        arm_client_id                   = os.environ["ARM_CLIENT_ID"],
        arm_client_secret               = "" if use_msi else os.environ["ARM_CLIENT_SECRET"],
        arm_tenant_id                   = os.environ["AZURE_TENANT_ID"],
        aad_tenant_id                   = aad_tenant_id,
        application_admin_client_id     = application_admin_client_id,
        application_admin_client_secret = application_admin_client_secret,

        # not directly used in the RP but used in templates
        tfstate_container_name          = os.environ["TERRAFORM_STATE_CONTAINER_NAME"],
        tfstate_resource_group_name     = os.environ["MGMT_RESOURCE_GROUP_NAME"],
        tfstate_storage_account_name    = os.environ["MGMT_STORAGE_ACCOUNT_NAME"],
        arm_environment                 = os.environ.get("ARM_ENVIRONMENT", "public"),
        azure_environment               = os.environ.get("AZURE_ENVIRONMENT", "AzureCloud"),
        aad_authority_url               = os.environ.get("AAD_AUTHORITY_URL", "https://login.microsoftonline.com"),
        microsoft_graph_fqdn            = os.environ.get("MICROSOFT_GRAPH_FQDN", "graph.microsoft.com"),
        arm_subscription_id             = os.environ["AZURE_SUBSCRIPTION_ID"],
    )


def _fetch_aad_credentials_from_kv(vm_msi_id: str | None, key_vault_url: str) -> tuple[str, str, str]:
    credential = ManagedIdentityCredential(client_id=vm_msi_id) if vm_msi_id else DefaultAzureCredential()
    with SecretClient(vault_url=key_vault_url, credential=credential) as kv:
        aad_tenant_id                   = _require_secret(kv, "auth-tenant-id")
        application_admin_client_id     = _require_secret(kv, "application-admin-client-id")
        application_admin_client_secret = _require_secret(kv, "application-admin-client-secret")
    return aad_tenant_id, application_admin_client_id, application_admin_client_secret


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
