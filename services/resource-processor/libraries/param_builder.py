from typing import Any
from libraries.messages import ResourceRequestMessage
from libraries.config import AppConfig

def build_template_params(param_names: list[str], message: ResourceRequestMessage, config: AppConfig) -> dict[str, Any]:
    if param_names is None:
        raise ValueError("param_names cannot be None")

    result: dict[str, Any] = {}
    missing: list[str] = []

    # always include the action in order to execute the correct action in the template
    result["action"] = message.action

    for param_name in param_names:
        # try to find the param in order of priorities:
        param_value = ""

        # 1. message.parameters
        if param_name in message.body["parameters"]:
            param_value = message.body["parameters"][param_name]

        # 2. config.template_params
        elif param_name in config.template_params:
            param_value = config.template_params[param_name]

        # 3. msg body root (e.g. id of the resource)
        elif param_name in message.body:
            param_value = message.body[param_name]

        # 4. if starts user_ then look in user object
        elif param_name.startswith("user_") and "user" in message.body and param_name[5:] in message.body["user"]:
            param_value = message.body["user"][param_name[5:]]

        else:
            missing.append(param_name)

        result[param_name] = param_value

    if missing:
        raise ValueError(f"Template declared parameters not found: {', '.join(missing)}")

    return result


def build_docker_env_vars(params: dict[str, Any]) -> list[str]:
    env_args: list[str] = []
    for key, value in params.items():
        env_args.extend(["-e", f"{key.upper()}={value}"])
    return env_args


# example service bus message for a workspace install operation:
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
