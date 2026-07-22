from unittest.mock import patch

import pytest
from resource_processor import set_up_config


@patch("resource_processor.get_app_config")
def test_set_up_config_returns_config_on_success(mock_get_app_config, app_config):
    mock_get_app_config.return_value = app_config

    assert set_up_config() is app_config


@patch("resource_processor.get_app_config")
def test_set_up_config_exits_when_a_required_env_var_is_missing(mock_get_app_config):
    mock_get_app_config.side_effect = KeyError("POSTGRES_FQDN")

    with pytest.raises(SystemExit) as exc_info:
        set_up_config()

    assert exc_info.value.code == 1
