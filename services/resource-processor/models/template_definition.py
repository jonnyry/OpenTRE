from dataclasses import dataclass
from typing import Any
import yaml
from libraries.logging import logger


@dataclass
class TemplateInput:
    name: str
    default: str | None = None


@dataclass
class TemplateDefinition:
    inputs: list[TemplateInput]
    actions: dict[str, str]           # action name -> script path
    outputs: dict[str, list[str]]     # output name -> actions it applies to
    raw: dict[str, Any]               # escape hatch for anything not modeled yet

    @classmethod
    def parse(cls, template_yaml: str) -> "TemplateDefinition | None":
        try:
            parsed = yaml.safe_load(template_yaml) or {}
        except yaml.YAMLError as e:
            logger.error(f"Failed to parse template YAML: {e}")
            return None

        return cls(
            inputs=[TemplateInput(name=i["name"], default=i.get("default")) for i in parsed.get("inputs") or []],
            actions={a["name"]: a["script"] for a in parsed.get("actions") or []},
            outputs={o["name"]: o.get("applyTo", []) for o in parsed.get("outputs") or []},
            raw=parsed,
        )

    def outputs_for_action(self, action: str) -> list[str]:
        return [name for name, apply_to in self.outputs.items() if action in apply_to]
