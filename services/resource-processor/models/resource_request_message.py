import json as json
from dataclasses import dataclass
from typing import Any


@dataclass
class ResourceRequestMessage:
    id: str
    operationId: str
    stepId: str
    action: str
    name: str
    version: str
    body: dict[str, Any]
    raw: str

    @classmethod
    def from_json(cls, raw: str) -> "ResourceRequestMessage":
        body: dict[str, Any] = json.loads(raw)
        return ResourceRequestMessage(
            id          = body.get("id", ""),
            operationId = body.get("operationId", ""),
            stepId      = body.get("stepId", ""),
            action      = body.get("action", ""),
            name        = body.get("name", ""),
            version     = body.get("version", ""),
            body        = body,
            raw         = raw
        )
