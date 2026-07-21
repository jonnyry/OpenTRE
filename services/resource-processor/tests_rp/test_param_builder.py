import json

import pytest

from libraries.param_builder import build_template_params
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


def test_boolean_and_list_values_keep_their_real_type_and_are_not_treated_as_missing(app_config):
    inputs = [TemplateInput(name="enable_backup"), TemplateInput(name="address_spaces")]
    message = _message({"parameters": {"enable_backup": False, "address_spaces": ["10.1.0.0/24"]}})

    result = build_template_params(inputs, message, app_config)

    # these come straight from the already-parsed JSON message, so no encoding/decoding is
    # needed at all - build_template_params just has to not mistake a falsy value for "missing".
    assert result == {
        "enable_backup": False,
        "address_spaces": ["10.1.0.0/24"],
    }


def test_null_parameter_value_becomes_empty_string(app_config):
    # written as a genuine JSON null would decode (via inputs.sh's `jq -r`) to the literal
    # 4-character text "null" for a `type=string` Terraform variable, not an empty value.
    inputs = [TemplateInput(name="optional_field")]
    message = _message({"parameters": {"optional_field": None}})

    result = build_template_params(inputs, message, app_config)

    assert result == {"optional_field": ""}
