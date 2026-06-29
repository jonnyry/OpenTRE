import dataclasses
import json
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
    parameters: dict[str, Any]
    workspaceId: str | None = None
    ownerId: str | None = None
    parentWorkspaceServiceId: str | None = None
    raw: str | None = None

    @classmethod
    def from_json(cls, raw: str) -> "ResourceRequestMessage":
        fields = {f.name for f in dataclasses.fields(cls)}
        return cls(**{k: v for k, v in json.loads(raw).items() if k in fields}, raw=raw)
