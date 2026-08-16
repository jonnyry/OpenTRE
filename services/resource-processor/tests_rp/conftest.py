import json
from unittest.mock import AsyncMock, MagicMock

import pytest
import pytest_asyncio
from libraries import credentials
from libraries.config import AppConfig
from models.resource_request_message import ResourceRequestMessage


@pytest_asyncio.fixture(autouse=True)
async def reset_postgres_credential():
    """
    libraries.credentials keeps a process-global cached credential. Without this, whichever
    test runs first would leak its patched/mocked credential into every test that follows.
    """
    credentials._postgres_credential = None
    yield
    credentials._postgres_credential = None


@pytest.fixture
def app_config() -> AppConfig:
    return AppConfig(
        resource_processor_version="1.2.3",
        vmss_msi_id="msi-id",
        number_processes=2,
        key_vault_url="https://kv-opentre.vault.azure.net/",
        registry_server="myregistry.azurecr.io",
        postgres_fqdn="psql-opentre.postgres.database.azure.com",
        postgres_port=5432,
        postgres_db_name="opentre_queue",
        postgres_user="resource-processor",
        postgres_schema_version="00005",
        template_params={
            "tre_id": "opentre",
            "azure_tenant_id": "tenant-id",
            "azure_subscription_id": "sub-id",
            "azure_location": "uksouth",
            "core_resource_group_name": "rg-opentre",
            "core_vnet_name": "vnet-opentre",
            "core_keyvault_name": "kv-opentre",
            "core_storage_account_name": "stopentre",
            "core_log_analytics_workspace_name": "log-opentre",
            "mgmt_resource_group_name": "rg-opentre-mgmt",
            "mgmt_storage_account_name": "stopentre",
            "mgmt_tfstate_container_name": "tfstate",
            "acr_name": "myregistry",
            "vmss_msi_id": "msi-id",
            "api_client_id": "api-client-id",
            "ui_client_id": "ui-client-id",
            "id_vmss_name": "id-vmss-name",
            "auto_grant_workspace_consent": "false",
            "enable_airlock_malware_scanning": "true",
            "airlock_malware_scan_result_topic_name": "malware-scan-result",
            "airlock_import_in_progress_storage_account_name": "stimport",
            "airlock_processor_storage_account_name": "stairlockp",
            "firewall_policy_id": "/subscriptions/sub-id/resourceGroups/rg-opentre/providers/Microsoft.Network/firewallPolicies/fw-opentre",
        },
    )


@pytest.fixture
def resource_request_message() -> ResourceRequestMessage:
    body = {
        "id": "resource-id",
        "operationId": "operation-id",
        "stepId": "step-id",
        "action": "install",
        "name": "opentre-workspace-base",
        "version": "1.0.0",
        "parameters": {"display_name": "my workspace"},
    }
    return ResourceRequestMessage.from_json(json.dumps(body))


def make_fake_pool(fetchall_result=None, fetchone_result=None, execute_side_effect=None):
    """
    A fully-wired fake psycopg_pool.AsyncConnectionPool. Explicitly sets __aenter__/__aexit__
    rather than relying on Mock's automatic async-magic-method handling, since a bare
    MagicMock()/AsyncMock() only auto-supports one level of "async with" before its
    auto-created children start defaulting to AsyncMock and breaking the next (sync) method
    call in the chain (pool.connection() and conn.cursor() are both sync methods in psycopg3).
    """
    cursor_mock = MagicMock()
    cursor_mock.__aenter__ = AsyncMock(return_value=cursor_mock)
    cursor_mock.__aexit__ = AsyncMock(return_value=False)
    cursor_mock.execute = AsyncMock(side_effect=execute_side_effect)
    cursor_mock.fetchall = AsyncMock(return_value=fetchall_result if fetchall_result is not None else [])
    cursor_mock.fetchone = AsyncMock(return_value=fetchone_result)

    conn_mock = MagicMock()
    conn_mock.__aenter__ = AsyncMock(return_value=conn_mock)
    conn_mock.__aexit__ = AsyncMock(return_value=False)
    conn_mock.cursor = MagicMock(return_value=cursor_mock)

    pool_mock = MagicMock()
    pool_mock.connection = MagicMock(return_value=conn_mock)
    return pool_mock, cursor_mock
