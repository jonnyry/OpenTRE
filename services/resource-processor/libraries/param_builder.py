from typing import Any

from libraries.config import AppConfig
from models.resource_request_message import ResourceRequestMessage
from models.template_definition import TemplateInput


def build_template_params(inputs: list[TemplateInput], message: ResourceRequestMessage, config: AppConfig) -> dict[str, Any]:
    if inputs is None:
        raise ValueError("inputs cannot be None")

    result: dict[str, Any] = {}
    missing: list[str] = []

    for input in inputs:
        param_name = input.name

        # try to find the param in order of priorities:
        param_value = ""
        found = False

        # 1. message.parameters
        if param_name in message.body["parameters"]:
            param_value = message.body["parameters"][param_name]
            found = True

        # 2. config.template_params
        elif param_name in config.template_params:
            param_value = config.template_params[param_name]
            found = True

        # 3. if starts user_ then look in user object
        elif param_name.startswith("user_") and "user" in message.body and param_name[5:] in message.body["user"]:
            param_value = message.body["user"][param_name[5:]]
            found = True

        # 4. msg body root (e.g. id of the resource)
        else:
            if param_name == "tre_resource_id":
                param_value = message.id
                found = True
            elif param_name == "template_name":
                param_value = message.name
                found = True
            elif param_name == "workspace_id":
                param_value = message.body.get("workspaceId", "")
                found = True
            elif param_name == "parent_service_id":
                param_value = message.body.get("parentWorkspaceServiceId", "")
                found = True
            elif param_name == "owner_id":
                param_value = message.body.get("ownerId", "")
                found = True

        if found:
            result[param_name] = _normalize_param_value(param_value)
        elif input.default is not None:
            result[param_name] = _normalize_param_value(input.default)
        else:
            missing.append(param_name)


    if missing:
        raise ValueError(f"Template declared parameters not found: {', '.join(missing)}")

    return result


def _normalize_param_value(value: Any) -> Any:
    """
    inputs.json is written as a single JSON object (see template_runner._write_inputs), so
    every value keeps its real type (string, bool, number, list, dict) straight through to
    Terraform - nothing here needs encoding. The one exception is None: written as JSON `null`
    it would decode via `jq -r` to the literal text "null" rather than an empty value, so it's
    normalised to an empty string instead.
    """
    return "" if value is None else value


# example queue message for a workspace install operation:
#
# {
#   "operationId": "456027cb-011f-425f-906b-c159aa16861d",
#   "stepId": "a4199217-961f-4019-b96a-53d11980e079",
#   "action": "install",
#   "id": "305c52d7-0000-0000-836b-bd87af506b20",
#   "name": "opentre-workspace-base",
#   "version": "1.0.4",
#   "parameters": {
#     "display_name": "aaa",
#     "description": "aaa",
#     "enable_airlock": true,
#     "app_service_plan_sku": "P1v3",
#     "storage_account_redundancy": "GRS",
#     "address_space_size": "small",
#     "address_spaces": [
#       "10.1.21.0/24"
#     ],
#     "auth_type": "Automatic",
#     "enable_backup": true,
#     "enable_dns_policy": false,
#     "create_aad_groups": false,
#     "aad_redirect_uris": [],
#     "configure_review_vms": false,
#     "address_space": "10.1.21.0/24",
#     "register_aad_application": true,
#     "workspace_owner_object_id": "a369d2cc-0000-0000-0000-ddc8b1e34000",
#     "tre_id": "opentre",
#     "azure_location": "uksouth",
#     "workspace_id": "0001"
#   }
# }
