from typing import Any
from libraries.messages import ResourceRequestMessage
from libraries.config import Config

def build_param_pool(param_names: list[str], message: ResourceRequestMessage, config: Config) -> dict[str, Any]:
    return _get_all_params(message, config)

def _get_all_params(message: ResourceRequestMessage, config: Config) -> dict[str, Any]:

    pool = {
        # Message root fields
        "template_action":                 message.action,
        "tre_id":                       config.tre_id,
        "tre_resource_id":                    message.workspaceId or "",
    }


    for key, value in message.parameters.items():
        if key not in pool:
            pool[key] = value

    return pool
