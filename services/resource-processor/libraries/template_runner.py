import os
import tempfile
import json
from typing import Any
from dataclasses import dataclass, field
from libraries.logging import logger
from models.resource_request_message import ResourceRequestMessage
from libraries.config import AppConfig
from libraries.param_builder import build_template_params
from libraries.shell_helper import run_shell_command
from models.template_definition import TemplateDefinition

@dataclass
class RunTemplateResult:
    success: bool
    message: str
    outputs: list[dict] = field(default_factory=list)

class TemplatePaths:
    template_yaml: str = "/template/template.yaml"
    template_base_yaml: str = "/template/template.base.yaml"
    base_inputs_file: str = "/inputs/inputs.base.env"
    inputs_file: str = "/inputs/inputs.env"
    outputs_json: str = "/outputs/outputs.json"


_INVOKER_LABEL = "opentre.invoker=true"


async def run_template(message: ResourceRequestMessage, config: AppConfig) -> RunTemplateResult:
    logger.info(f"{message.action} action starting for {message.id}...")

    try:
        image = f"{config.registry_server}/opentre/templates/{message.name}:{message.version}"

        if not await _az_login(config):
            return RunTemplateResult(success=False, message="Azure login failed")

        if not await _acr_login(config):
            return RunTemplateResult(success=False, message="ACR login failed")

        if not await _pull_image(image):
            return RunTemplateResult(success=False, message=f"Failed to pull image {image}")

        return await _run_container(image, message, config)
    except Exception as e:
        logger.exception(f"{message.action} action failed for {message.id}")
        return RunTemplateResult(success=False, message=f"{message.action} action failed: {e}")


async def _az_login(config: AppConfig) -> bool:
    cmd = ["az", "login", "--identity", "--client-id", config.vmss_msi_id, "--output", "table"]
    result = await run_shell_command(cmd, "Azure login")
    return result.returncode == 0


async def _acr_login(config: AppConfig) -> bool:
    acr_name = config.registry_server.split(".")[0]
    result = await run_shell_command(["az", "acr", "login", "--name", acr_name], "ACR login")
    return result.returncode == 0


async def _pull_image(image: str) -> bool:
    result = await run_shell_command(["docker", "pull", image], f"Pull {image}")
    return result.returncode == 0


async def _run_container(image: str, message: ResourceRequestMessage, config: AppConfig) -> RunTemplateResult:
    with tempfile.TemporaryDirectory() as work_dir:
        create_result = await run_shell_command(
            ["docker", "create", "--label", _INVOKER_LABEL, image, message.action],
            f"docker create {image}",
        )
        if create_result.returncode != 0:
            return RunTemplateResult(success=False, message=f"Failed to create container for {image}: {create_result.stderr}")

        container_id = create_result.stdout.strip()

        try:
            base_template_yaml = await _copy_text_from_container(container_id, TemplatePaths.template_base_yaml, work_dir)
            if base_template_yaml is None:
                return RunTemplateResult(success=False, message=f"Could not read base template YAML from {image}")

            base_template = TemplateDefinition.parse(base_template_yaml)
            if base_template is None:
                return RunTemplateResult(success=False, message=f"Could not parse base template YAML from {image}")

            template_yaml = await _copy_text_from_container(container_id, TemplatePaths.template_yaml, work_dir)
            if template_yaml is None:
                return RunTemplateResult(success=False, message=f"Could not read template YAML from {image}")

            template = TemplateDefinition.parse(template_yaml)
            if template is None:
                return RunTemplateResult(success=False, message=f"Could not parse template YAML from {image}")

            if message.action not in template.actions:
                return RunTemplateResult(success=False, message=f"Action '{message.action}' is not defined for template {image}")

            expected_outputs = template.outputs_for_action(message.action)

            base_params = build_template_params(base_template.inputs, message, config)
            params = build_template_params(template.inputs, message, config)

            base_inputs_file = _write_inputs(work_dir, os.path.basename(TemplatePaths.base_inputs_file), base_params)
            inputs_file = _write_inputs(work_dir, os.path.basename(TemplatePaths.inputs_file), params)

            copy_in_result = await run_shell_command(
                ["docker", "cp", base_inputs_file, f"{container_id}:{TemplatePaths.base_inputs_file}"],
                f"Copy base inputs into {container_id}",
            )
            if copy_in_result.returncode != 0:
                return RunTemplateResult(success=False, message=f"Failed to copy base inputs into container: {copy_in_result.stderr}")

            copy_in_result = await run_shell_command(
                ["docker", "cp", inputs_file, f"{container_id}:{TemplatePaths.inputs_file}"],
                f"Copy inputs into {container_id}",
            )
            if copy_in_result.returncode != 0:
                return RunTemplateResult(success=False, message=f"Failed to copy inputs into container: {copy_in_result.stderr}")

            run_result = await run_shell_command(["docker", "start", "--attach", container_id], f"docker run {image}")

            outputs_file = os.path.join(work_dir, os.path.basename(TemplatePaths.outputs_json))
            if expected_outputs:
                await run_shell_command(
                    ["docker", "cp", f"{container_id}:{TemplatePaths.outputs_json}", outputs_file],
                    f"Copy outputs from {container_id}",
                )
        finally:
            await run_shell_command(["docker", "rm", "-f", container_id], f"Remove container {container_id}")

        if run_result.returncode != 0:
            return RunTemplateResult(success=False, message=f"Container exited with code {run_result.returncode}: {run_result.stderr}")

        outputs = _read_outputs(outputs_file) if expected_outputs else []

        reported_names = {output["name"] for output in outputs}
        missing_outputs = [name for name in expected_outputs if name not in reported_names]
        if missing_outputs:
            return RunTemplateResult(success=False, message=f"Template declared outputs not produced: {', '.join(missing_outputs)}")

    return RunTemplateResult(success=True, message=f"{message.action} completed successfully", outputs=outputs)


async def _copy_text_from_container(container_id: str, container_path: str, work_dir: str) -> str | None:
    local_file = os.path.join(work_dir, os.path.basename(container_path))
    result = await run_shell_command(
        ["docker", "cp", f"{container_id}:{container_path}", local_file],
        f"Copy {container_path} from {container_id}",
    )
    if result.returncode != 0:
        return None
    try:
        with open(local_file) as f:
            return f.read()
    except OSError as e:
        logger.error(f"Failed to read {container_path}: {e}")
        return None


def _write_inputs(inputs_dir: str, filename: str, params: dict[str, Any]) -> str:
    inputs_file = os.path.join(inputs_dir, filename)
    with open(inputs_file, "w") as f:
        for key, value in params.items():
            f.write(f"{key}={value}\n")
    return inputs_file


def _read_outputs(outputs_file: str) -> list[dict]:
    if not os.path.exists(outputs_file):
        return []
    try:
        with open(outputs_file) as f:
            raw_outputs: dict[str, dict[str, Any]] = json.load(f)
    except (json.JSONDecodeError, OSError) as e:
        logger.error(f"Failed to read outputs: {e}")
        return []

    return [
        {"name": name, "value": _parse_output_value(entry.get("value")), "type": entry.get("type")}
        for name, entry in raw_outputs.items()
    ]


def _parse_output_value(value: Any) -> Any:
    """
    https://github.com/microsoft/AzureTRE/blob/d8bcd74d71a154dd3c21426e298a258cd53938d9/resource_processor/vmss_porter/runner.py#L266

    Terraform/OpenTofu outputs of list/map values are jsonencode()'d into plain
    strings by convention (matching the string/bool/number/object/file types the
    API's Output model expects). Deserialise those back into their native
    dict/list before sending them on, same as the old Porter-based output handling.

    TODO: Fix this properly (facepalm)
    """
    if isinstance(value, str) and ("{" in value or "[" in value):
        try:
            return json.loads(value.replace("\\", ""))
        except (json.JSONDecodeError, TypeError):
            return value

    return value


async def cleanup_orphaned_containers() -> None:
    result = await run_shell_command(
        ["docker", "container", "prune", "-f", "--filter", f"label={_INVOKER_LABEL}"],
        "Prune orphaned template containers",
    )
    if result.returncode != 0:
        logger.error(f"Failed to prune orphaned template containers: {result.stderr}")
