from dataclasses import dataclass
from typing import Any
import yaml
from libraries.logging import logger


@dataclass
class TemplateDefinition:
    inputs: list[str]
    actions: dict[str, str]  # action name -> script path
    raw: dict[str, Any]      # escape hatch for anything not modeled yet

    @classmethod
    def parse(cls, template_yaml: str) -> "TemplateDefinition | None":
        try:
            parsed = yaml.safe_load(template_yaml) or {}
        except yaml.YAMLError as e:
            logger.error(f"Failed to parse template YAML: {e}")
            return None

        return cls(
            inputs=[i["name"] for i in parsed.get("inputs", [])],
            actions={a["name"]: a["script"] for a in parsed.get("actions", [])},
            raw=parsed,
        )
