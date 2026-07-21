import base64
import json

import pytest

from libraries.param_builder import build_template_params, format_param_value
from models.resource_request_message import ResourceRequestMessage
from models.template_definition import TemplateInput


def _message(body: dict) -> ResourceRequestMessage:
    body.setdefault("parameters", {})
    return ResourceRequestMessage.from_json(json.dumps(body))


def test_build_template_params_raises_if_inputs_is_none():
    with pytest.raises(ValueError, match="inputs cannot be None"):
        build_template_params(None, _message({}), None)  # pyright: ignore[reportArgumentType]


def test_prefers_message_parameters_over_config_and_defaults(app_config):
    inputs = [TemplateInput(name="display_name", default="fallback")]
    message = _message({"parameters": {"display_name": "from message"}})
    app_config.template_params["display_name"] = "from config"

    result = build_template_params(inputs, message, app_config)

    assert result == {"display_name": "from message"}


def test_falls_back_to_config_template_params(app_config):
    inputs = [TemplateInput(name="tre_id")]
    message = _message({})

    result = build_template_params(inputs, message, app_config)

    assert result == {"tre_id": app_config.template_params["tre_id"]}


def test_user_prefixed_param_looked_up_in_user_object(app_config):
    inputs = [TemplateInput(name="user_email")]
    message = _message({"user": {"email": "researcher@example.com"}})

    result = build_template_params(inputs, message, app_config)

    assert result == {"user_email": "researcher@example.com"}


@pytest.mark.parametrize("param_name, body_extra, expected", [
    ("tre_resource_id", {}, "resource-id"),
    ("template_name", {}, "opentre-workspace-base"),
    ("workspace_id", {"workspaceId": "ws-123"}, "ws-123"),
    ("workspace_id", {}, ""),
    ("parent_service_id", {"parentWorkspaceServiceId": "svc-123"}, "svc-123"),
    ("owner_id", {"ownerId": "owner-123"}, "owner-123"),
])
def test_falls_back_to_well_known_message_body_fields(app_config, param_name, body_extra, expected):
    inputs = [TemplateInput(name=param_name)]
    body = {"id": "resource-id", "name": "opentre-workspace-base", **body_extra}

    result = build_template_params(inputs, _message(body), app_config)

    assert result == {param_name: expected}


def test_uses_input_default_when_value_not_found_anywhere(app_config):
    inputs = [TemplateInput(name="not_configured_anywhere", default="the-default")]

    result = build_template_params(inputs, _message({}), app_config)

    assert result == {"not_configured_anywhere": "the-default"}


def test_raises_listing_all_missing_params_when_no_value_or_default(app_config):
    inputs = [TemplateInput(name="missing_one"), TemplateInput(name="missing_two")]

    with pytest.raises(ValueError, match="missing_one, missing_two"):
        build_template_params(inputs, _message({}), app_config)


def test_boolean_values_are_not_treated_as_missing(app_config):
    inputs = [TemplateInput(name="enable_backup")]
    message = _message({"parameters": {"enable_backup": False}})

    result = build_template_params(inputs, message, app_config)

    assert result == {"enable_backup": "false"}


@pytest.mark.parametrize("value, expected", [
    (True, "true"),
    (False, "false"),
    ("plain string", "plain string"),
    (42, "42"),
])
def test_format_param_value_scalars(value, expected):
    assert format_param_value(value) == expected


@pytest.mark.parametrize("value", [
    ["10.1.0.0/24", "10.1.1.0/24"],
    {"key": "value"},
])
def test_format_param_value_encodes_lists_and_dicts_as_base64_json(value):
    result = format_param_value(value)

    assert json.loads(base64.b64decode(result)) == value


def test_format_param_value_none_becomes_empty_string():
    # not str(None): a literal "None" would previously get written into inputs.env for any
    # parameter whose value is JSON null.
    assert format_param_value(None) == ""
