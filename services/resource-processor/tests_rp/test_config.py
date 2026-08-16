from unittest.mock import MagicMock, patch

import pytest
from libraries import config
from libraries.config import get_app_config, get_log_config, try_int

REQUIRED_ENV_VARS = {
    "VMSS_MSI_ID": "msi-id",
    "KEY_VAULT_URL": "https://kv-opentre.vault.azure.net/",
    "NUMBER_PROCESSES": "3",
    "REGISTRY_SERVER": "myregistry.azurecr.io",
    "POSTGRES_FQDN": "psql-opentre.postgres.database.azure.com",
    "OPENTRE_QUEUE_DB_NAME": "opentre_queue",
    "POSTGRES_USER": "resource-processor",
    "OPENTRE_QUEUE_DB_SCHEMA_VERSION": "00005",
    "TRE_ID": "opentre",
    "AZURE_TENANT_ID": "tenant-id",
    "AZURE_SUBSCRIPTION_ID": "sub-id",
    "AZURE_LOCATION": "uksouth",
    "CORE_RESOURCE_GROUP_NAME": "rg-opentre",
    "CORE_VNET_NAME": "vnet-opentre",
    "CORE_KEYVAULT_NAME": "kv-opentre",
    "CORE_STORAGE_ACCOUNT_NAME": "stopentre",
    "CORE_LOG_ANALYTICS_WORKSPACE_NAME": "log-opentre",
    "MGMT_RESOURCE_GROUP_NAME": "rg-opentre-mgmt",
    "MGMT_STORAGE_ACCOUNT_NAME": "stopentre",
    "MGMT_TFSTATE_CONTAINER_NAME": "tfstate",
    "ACR_NAME": "myregistry",
    "API_CLIENT_ID": "api-client-id",
    "UI_CLIENT_ID": "ui-client-id",
    "ID_VMSS_NAME": "id-vmss-name",
    "AUTO_GRANT_WORKSPACE_CONSENT": "false",
    "ENABLE_AIRLOCK_MALWARE_SCANNING": "true",
    "AIRLOCK_MALWARE_SCAN_RESULT_TOPIC_NAME": "malware-scan-result",
    "AIRLOCK_IMPORT_IN_PROGRESS_STORAGE_ACCOUNT_NAME": "stimport",
    "AIRLOCK_PROCESSOR_STORAGE_ACCOUNT_NAME": "stairlockp",
    "FIREWALL_POLICY_ID": "/subscriptions/sub-id/.../fw-opentre",
}


@pytest.fixture
def env(monkeypatch):
    for key, value in REQUIRED_ENV_VARS.items():
        monkeypatch.setenv(key, value)


@pytest.fixture
def no_key_vault_fetch():
    with patch("libraries.config._fetch_aad_credentials_from_kv", return_value=("client-id", "client-secret")) as mock:
        yield mock


def test_get_app_config_reads_required_fields_from_environment(env, no_key_vault_fetch):
    app_config = get_app_config()

    assert app_config.vmss_msi_id == "msi-id"
    assert app_config.number_processes == 3
    assert app_config.key_vault_url == "https://kv-opentre.vault.azure.net/"
    assert app_config.registry_server == "myregistry.azurecr.io"
    assert app_config.postgres_fqdn == "psql-opentre.postgres.database.azure.com"
    assert app_config.postgres_db_name == "opentre_queue"
    assert app_config.postgres_user == "resource-processor"
    assert app_config.postgres_schema_version == "00005"
    assert app_config.template_params["tre_id"] == "opentre"
    assert app_config.template_params["azure_location"] == "uksouth"


def test_get_app_config_calls_fetch_aad_credentials_from_kv(env, no_key_vault_fetch):
    get_app_config()

    no_key_vault_fetch.assert_called_once_with("msi-id", "https://kv-opentre.vault.azure.net/")


def test_get_app_config_defaults_number_processes_to_1_when_value_is_not_numeric(env, monkeypatch, no_key_vault_fetch):
    monkeypatch.setenv("NUMBER_PROCESSES", "not-a-number")
    assert get_app_config().number_processes == 1


def test_get_app_config_raises_key_error_when_a_required_var_is_missing(env, monkeypatch, no_key_vault_fetch):
    monkeypatch.delenv("REGISTRY_SERVER")

    with pytest.raises(KeyError, match="REGISTRY_SERVER"):
        get_app_config()


def test_fetch_aad_credentials_from_kv_reads_both_secrets():
    secret_client_mock = MagicMock()
    secret_client_mock.__enter__.return_value = secret_client_mock
    secret_client_mock.__exit__.return_value = False
    secret_client_mock.get_secret.side_effect = lambda name: MagicMock(value=f"value-of-{name}")

    with patch("libraries.config.ManagedIdentityCredential") as mock_credential_cls, \
            patch("libraries.config.SecretClient", return_value=secret_client_mock) as mock_secret_client_cls:
        result = config._fetch_aad_credentials_from_kv("msi-id", "https://kv-opentre.vault.azure.net/")

    mock_credential_cls.assert_called_once_with(client_id="msi-id")
    mock_secret_client_cls.assert_called_once_with(
        vault_url="https://kv-opentre.vault.azure.net/", credential=mock_credential_cls.return_value
    )
    assert result == ("value-of-application-admin-client-id", "value-of-application-admin-client-secret")


def test_fetch_aad_credentials_from_kv_raises_if_secret_has_no_value():
    secret_client_mock = MagicMock()
    secret_client_mock.__enter__.return_value = secret_client_mock
    secret_client_mock.__exit__.return_value = False
    secret_client_mock.get_secret.return_value = MagicMock(value=None)

    with patch("libraries.config.ManagedIdentityCredential"), \
            patch("libraries.config.SecretClient", return_value=secret_client_mock):
        with pytest.raises(ValueError, match="has no value"):
            config._fetch_aad_credentials_from_kv("msi-id", "https://kv-opentre.vault.azure.net/")


def test_get_log_config_uses_env_vars_with_defaults(monkeypatch):
    monkeypatch.delenv("LOGGING_LEVEL", raising=False)
    monkeypatch.delenv("APPLICATIONINSIGHTS_CONNECTION_STRING", raising=False)
    monkeypatch.delenv("OTEL_RESOURCE_ATTRIBUTES", raising=False)
    monkeypatch.delenv("OTEL_EXPERIMENTAL_RESOURCE_DETECTORS", raising=False)

    log_config = get_log_config()

    assert log_config.logging_level == "INFO"
    assert log_config.application_insights_connection_string is None
    assert log_config.otel_resource_attributes is None
    assert log_config.otel_experimental_resource_detectors is None


def test_get_log_config_reads_set_env_vars(monkeypatch):
    monkeypatch.setenv("LOGGING_LEVEL", "DEBUG")
    monkeypatch.setenv("APPLICATIONINSIGHTS_CONNECTION_STRING", "InstrumentationKey=abc")

    log_config = get_log_config()

    assert log_config.logging_level == "DEBUG"
    assert log_config.application_insights_connection_string == "InstrumentationKey=abc"


@pytest.mark.parametrize("value, default, expected", [
    ("5", 1, 5),
    (None, 1, 1),
    ("not-a-number", 7, 7),
    ("0", 1, 0),
])
def test_try_int(value, default, expected):
    assert try_int(value, default) == expected
