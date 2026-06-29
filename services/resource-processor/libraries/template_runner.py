import asyncio
import json
import os
import tempfile
import yaml
from dataclasses import dataclass, field
from typing import Any
from libraries.logging import logger
from libraries.messages import ResourceRequestMessage
from libraries.config import Config


@dataclass
class ActionResult:
    success: bool
    message: str
    outputs: list[dict] = field(default_factory=list)


async def invoke_action(message: ResourceRequestMessage, config: Config) -> ActionResult:
    logger.info(f"{message.action} action starting for {message.id}...")

    if not await _az_login(config):
        return ActionResult(success=False, message="Azure login failed")

    if not await _acr_login(config):
        return ActionResult(success=False, message="ACR login failed")

    image = f"{config.registry_server}/opentre/templates/{message.name}:{message.version}"

    param_names = await _read_template_params(image)
    if param_names is None:
        return ActionResult(success=False, message=f"Could not read /template.yaml from {image}")

    pool = _build_values_pool(message, config)
    missing = [name for name in param_names if name not in pool]
    if missing:
        return ActionResult(success=False, message=f"Template declared parameters with no available value: {', '.join(missing)}")

    with tempfile.TemporaryDirectory() as outputs_dir:
        returncode, stderr = await _run_container(message, config, image, param_names, pool, outputs_dir)

        if returncode != 0:
            return ActionResult(success=False, message=f"Container exited with code {returncode}: {stderr}")

        outputs = _read_outputs(outputs_dir)

    return ActionResult(success=True, message=f"{message.action} completed successfully", outputs=outputs)


async def _read_template_params(image: str) -> list[str] | None:
    returncode, stdout, _ = await _run_command(
        ["docker", "run", "--rm", "--entrypoint", "cat", image, "/template.yaml"],
        f"Read template.yaml from {image}",
    )
    if returncode != 0 or not stdout:
        return None
    try:
        data = yaml.safe_load(stdout)
        return [p["name"] for p in data.get("parameters", [])]
    except (yaml.YAMLError, KeyError, TypeError) as e:
        logger.error(f"Failed to parse /template.yaml: {e}")
        return None


async def _az_login(config: Config) -> bool:
    if config.vm_msi_id:
        cmd = ["az", "login", "--identity", "--client-id", config.vm_msi_id]
    else:
        cmd = ["az", "login", "--service-principal",
               "--username", config.arm_client_id,
               "--password", config.arm_client_secret,
               "--tenant", config.arm_tenant_id]
    returncode, _, _ = await _run_command(cmd, "Azure login")
    return returncode == 0


async def _acr_login(config: Config) -> bool:
    acr_name = config.registry_server.split(".")[0]
    returncode, _, _ = await _run_command(["az", "acr", "login", "--name", acr_name], "ACR login")
    return returncode == 0


async def _run_container(
    message: ResourceRequestMessage,
    config: Config,
    image: str,
    param_names: list[str],
    pool: dict,
    outputs_dir: str,
) -> tuple[int, str | None]:
    env_args = []
    for k, v in _build_env(message, param_names, pool).items():
        env_args.extend(["-e", f"{k}={v}"])

    cmd = [
        "docker", "run", "--rm",
        "-v", f"{outputs_dir}:/outputs",
        *env_args,
        image,
    ]

    returncode, _, stderr = await _run_command(cmd, f"docker run {image}")
    return returncode, stderr


def _build_env(message: ResourceRequestMessage, param_names: list[str], pool: dict[str, Any]) -> dict[str, str]:
    env = {"ACTION": message.action}
    for name in param_names:
        env[name.upper()] = str(pool[name])
    return env


def _build_values_pool(message: ResourceRequestMessage, config: Config) -> dict[str, Any]:
    pool = {
        # Infrastructure from config
        "tfstate_resource_group_name":     config.tfstate_resource_group_name,
        "tfstate_storage_account_name":    config.tfstate_storage_account_name,
        "tfstate_container_name":          config.tfstate_container_name,
        "arm_environment":                 config.arm_environment,
        "azure_environment":               config.azure_environment,
        "aad_authority_url":               config.aad_authority_url,
        "microsoft_graph_fqdn":            config.microsoft_graph_fqdn,
        "arm_subscription_id":             config.arm_subscription_id,
        "arm_client_id":                   config.arm_client_id,
        "arm_client_secret":               config.arm_client_secret,
        "arm_tenant_id":                   config.arm_tenant_id,
        "aad_tenant_id":                   config.aad_tenant_id or "",
        "application_admin_client_id":     config.application_admin_client_id or "",
        "application_admin_client_secret": config.application_admin_client_secret or "",
        "registry_server":                 config.registry_server,
        "key_vault_url":                   config.key_vault_url or "",
        # Message root fields
        "opentre_id":                      message.id,
        "action":                          message.action,
        "workspace_id":                    message.workspaceId or "",
        "parent_service_id":               message.parentWorkspaceServiceId or "",
        "owner_id":                        message.ownerId or "",
    }
    # User-supplied parameters — only fill values not already provided by config
    for k, v in message.parameters.items():
        if k not in pool:
            pool[k] = v
    return pool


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


async def _run_command(cmd: list[str], description: str) -> tuple[int, str | None, str | None]:
    logger.debug(f"Executing: {description}")
    proc = await asyncio.create_subprocess_exec(
        *cmd,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()

    stdout_text = stdout.decode() if stdout else None
    stderr_text = stderr.decode() if stderr else None

    if stdout_text:
        logger.info(f"[{description}] {stdout_text}")
    if stderr_text:
        logger.warning(f"[{description}] {stderr_text}")

    if proc.returncode != 0:
        logger.error(f"{description} failed with return code {proc.returncode}")
    else:
        logger.debug(f"{description} completed successfully")

    assert proc.returncode is not None
    return proc.returncode, stdout_text, stderr_text
