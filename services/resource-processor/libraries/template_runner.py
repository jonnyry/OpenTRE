import os
import tempfile
import json
import yaml
from typing import Any
from dataclasses import dataclass, field
from libraries.logging import logger
from libraries.messages import ResourceRequestMessage
from libraries.config import AppConfig
from libraries.param_builder import build_template_params
from libraries.shell_helper import run_shell_command

@dataclass
class RunTemplateResult:
    success: bool
    message: str
    outputs: list[dict] = field(default_factory=list)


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

        base_param_names = await _read_base_template_params(image)
        if base_param_names is None:
            return RunTemplateResult(success=False, message=f"Could not read base template inputs from {image}")

        param_names = await _read_template_params(image)
        if param_names is None:
            return RunTemplateResult(success=False, message=f"Could not read template inputs from {image}")

        base_params = build_template_params(base_param_names, message, config)
        params = build_template_params(param_names, message, config)

        invoke_result = await _invoke_template(image, message.action, base_params, params)

        if invoke_result.returncode != 0:
            return RunTemplateResult(success=False, message=f"Container exited with code {invoke_result.returncode}: {invoke_result.stderr}")

        return RunTemplateResult(success=True, message=f"{message.action} completed successfully", outputs=invoke_result.outputs)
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


async def _read_base_template_params(image: str) -> list[str] | None:
    result = await run_shell_command(
        ["docker", "run", "--rm", "--entrypoint", "/template/base/get-base-template-yaml.sh", image],
        f"Read base template YAML from {image}",
    )
    if result.returncode != 0 or not result.stdout:
        return None
    return _extract_input_names(result.stdout)


async def _read_template_params(image: str) -> list[str] | None:
    result = await run_shell_command(
        ["docker", "run", "--rm", "--entrypoint", "/template/base/get-template-yaml.sh", image],
        f"Read template YAML from {image}",
    )
    if result.returncode != 0 or not result.stdout:
        return None
    return _extract_input_names(result.stdout)


def _extract_input_names(template_yaml: str) -> list[str] | None:
    try:
        parsed = yaml.safe_load(template_yaml) or {}
    except yaml.YAMLError as e:
        logger.error(f"Failed to parse template YAML: {e}")
        return None

    return [input_["name"] for input_ in parsed.get("inputs", [])]


_INVOKER_LABEL = "opentre.invoker=true"

@dataclass
class InvokeTemplateResult:
    returncode: int
    stderr: str | None
    outputs: list[dict] = field(default_factory=list)


async def _invoke_template(image: str, action: str, base_params: dict[str, Any], params: dict[str, Any]) -> InvokeTemplateResult:

    with tempfile.TemporaryDirectory() as inputs_dir, tempfile.TemporaryDirectory() as outputs_dir:
        base_inputs_file = _write_inputs(inputs_dir, "inputs.base.env", base_params)
        inputs_file = _write_inputs(inputs_dir, "inputs.env", params)

        create_result = await run_shell_command(
            ["docker", "create", "--label", _INVOKER_LABEL, image, action],
            f"docker create {image}",
        )
        if create_result.returncode != 0:
            return InvokeTemplateResult(create_result.returncode, create_result.stderr)

        container_id = create_result.stdout.strip()

        try:
            copy_in_result = await run_shell_command(
                ["docker", "cp", base_inputs_file, f"{container_id}:/inputs/inputs.base.env"],
                f"Copy base inputs into {container_id}",
            )
            if copy_in_result.returncode != 0:
                return InvokeTemplateResult(copy_in_result.returncode, copy_in_result.stderr)

            copy_in_result = await run_shell_command(
                ["docker", "cp", inputs_file, f"{container_id}:/inputs/inputs.env"],
                f"Copy inputs into {container_id}",
            )
            if copy_in_result.returncode != 0:
                return InvokeTemplateResult(copy_in_result.returncode, copy_in_result.stderr)

            result = await run_shell_command(["docker", "start", "--attach", container_id], f"docker run {image}")

            outputs_file = os.path.join(outputs_dir, "outputs.json")
            await run_shell_command(
                ["docker", "cp", f"{container_id}:/outputs/outputs.json", outputs_file],
                f"Copy outputs from {container_id}",
            )
        finally:
            await run_shell_command(["docker", "rm", "-f", container_id], f"Remove container {container_id}")

        outputs = _read_outputs(outputs_dir)

    return InvokeTemplateResult(result.returncode, result.stderr, outputs)


def _write_inputs(inputs_dir: str, filename: str, params: dict[str, Any]) -> str:
    inputs_file = os.path.join(inputs_dir, filename)
    with open(inputs_file, "w") as f:
        for key, value in params.items():
            f.write(f"{key}={value}\n")
    return inputs_file


def _read_outputs(outputs_dir: str) -> list[dict]:
    outputs_file = os.path.join(outputs_dir, "outputs.json")
    if not os.path.exists(outputs_file):
        return []
    try:
        with open(outputs_file) as f:
            return json.load(f)
    except (json.JSONDecodeError, OSError) as e:
        logger.error(f"Failed to read outputs: {e}")
        return []


async def cleanup_orphaned_containers() -> None:
    result = await run_shell_command(
        ["docker", "container", "prune", "-f", "--filter", f"label={_INVOKER_LABEL}"],
        "Prune orphaned template containers",
    )
    if result.returncode != 0:
        logger.error(f"Failed to prune orphaned template containers: {result.stderr}")
