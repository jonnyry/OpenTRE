import json
from unittest.mock import AsyncMock, patch

import pytest
from libraries.shell_helper import ShellCommandResult
from libraries.template_runner import (
    TemplatePaths,
    _acr_login,
    _az_login,
    _pull_image,
    cleanup_orphaned_containers,
    run_template,
)

pytestmark = pytest.mark.asyncio

VALID_TEMPLATE_YAML = """
inputs:
  - name: display_name
actions:
  - name: install
    script: install.sh
outputs:
  - name: connection_uri
    applyTo: [install]
"""

VALID_BASE_TEMPLATE_YAML = """
inputs: []
actions:
  - name: install
    script: base_install.sh
outputs: []
"""


class FakeDockerRuntime:
    """
    Fakes libraries.template_runner.run_shell_command for the docker/az calls made by
    run_template()/_run_container(), so the real parsing, param-building and output-reading
    code in _run_container runs against real (temp) files rather than being mocked away too.
    """

    def __init__(self, *, container_id="container-123", base_template_yaml=VALID_BASE_TEMPLATE_YAML,
                 template_yaml=VALID_TEMPLATE_YAML, run_returncode=0, run_stderr="", outputs_json=None):
        self.container_id = container_id
        self.base_template_yaml = base_template_yaml
        self.template_yaml = template_yaml
        self.run_returncode = run_returncode
        self.run_stderr = run_stderr
        self.outputs_json = outputs_json
        self.calls: list[tuple[list[str], str]] = []
        self.overrides: dict[str, ShellCommandResult] = {}

    async def __call__(self, cmd: list[str], description: str) -> ShellCommandResult:
        self.calls.append((cmd, description))

        if description in self.overrides:
            return self.overrides[description]

        if cmd[:2] == ["az", "login"] or cmd[:3] == ["az", "acr", "login"] or cmd[:2] == ["docker", "pull"]:
            return ShellCommandResult(0, "", "")

        if cmd[:2] == ["docker", "create"]:
            return ShellCommandResult(0, f"{self.container_id}\n", "")

        if cmd[:2] == ["docker", "cp"] and cmd[2].startswith(f"{self.container_id}:"):
            container_path = cmd[2].split(":", 1)[1]
            local_file = cmd[3]
            content = {
                TemplatePaths.template_base_yaml: self.base_template_yaml,
                TemplatePaths.template_yaml: self.template_yaml,
                TemplatePaths.outputs_json: self.outputs_json,
            }.get(container_path)
            if content is None:
                return ShellCommandResult(1, "", f"no such file: {container_path}")
            with open(local_file, "w") as f:
                f.write(content)
            return ShellCommandResult(0, "", "")

        if cmd[:2] == ["docker", "cp"]:
            return ShellCommandResult(0, "", "")  # copying inputs into the container

        if cmd[:2] == ["docker", "start"]:
            return ShellCommandResult(self.run_returncode, "", self.run_stderr)

        if cmd[:2] == ["docker", "rm"]:
            return ShellCommandResult(0, "", "")

        raise AssertionError(f"Unexpected shell command: {cmd}")

    def command_descriptions(self) -> list[str]:
        return [description for _, description in self.calls]


@pytest.fixture
def docker(app_config, resource_request_message):
    return FakeDockerRuntime()


async def _run(docker_runtime, app_config, resource_request_message):
    with patch("libraries.template_runner.run_shell_command", new=docker_runtime):
        return await run_template(resource_request_message, app_config)


# ── run_template / _run_container happy paths ───────────────────────────────

async def test_run_template_success_returns_outputs(app_config, resource_request_message, docker):
    docker.outputs_json = json.dumps({"connection_uri": {"value": "https://ws.example.com", "type": "string"}})

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is True
    assert result.outputs == [{"name": "connection_uri", "value": "https://ws.example.com", "type": "string"}]
    assert docker.calls[-1][0][:3] == ["docker", "rm", "-f"]  # container is always cleaned up


async def test_run_template_success_returns_native_list_output(app_config, resource_request_message):
    # a non-jsonencode()'d terraform list output: tofu reports a real JSON array as the value
    # and a [kind, element-type] pair as the type - see libraries.template_runner._output_type_label
    template_yaml_with_list_output = """
inputs:
  - name: display_name
actions:
  - name: install
    script: install.sh
outputs:
  - name: address_spaces
    applyTo: [install]
"""
    docker = FakeDockerRuntime(
        template_yaml=template_yaml_with_list_output,
        outputs_json=json.dumps({"address_spaces": {"value": ["10.1.0.0/24"], "type": ["list", "string"]}}),
    )

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is True
    assert result.outputs == [{"name": "address_spaces", "value": ["10.1.0.0/24"], "type": "list"}]


async def test_run_template_success_when_action_declares_no_outputs(app_config, resource_request_message):
    template_yaml_no_outputs = """
inputs:
  - name: display_name
actions:
  - name: install
    script: install.sh
outputs: []
"""
    docker = FakeDockerRuntime(template_yaml=template_yaml_no_outputs)

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is True
    assert result.outputs == []
    assert not any(desc.startswith("Copy outputs") for desc in docker.command_descriptions())


# ── run_template failure paths ──────────────────────────────────────────────

async def test_run_template_fails_when_azure_login_fails(app_config, resource_request_message, docker):
    docker.overrides["Azure login"] = ShellCommandResult(1, "", "login failed")

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is False
    assert result.message == "Azure login failed"
    # nothing docker-related should have been attempted
    assert not any(cmd[0] == "docker" for cmd, _ in docker.calls)


async def test_run_template_fails_when_acr_login_fails(app_config, resource_request_message, docker):
    docker.overrides["ACR login"] = ShellCommandResult(1, "", "acr login failed")

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is False
    assert result.message == "ACR login failed"


async def test_run_template_fails_when_image_pull_fails(app_config, resource_request_message, docker):
    image = f"{app_config.registry_server}/opentre/templates/{resource_request_message.name}:{resource_request_message.version}"
    docker.overrides[f"Pull {image}"] = ShellCommandResult(1, "", "not found")

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is False
    assert result.message == f"Failed to pull image {image}"


async def test_run_container_fails_when_docker_create_fails(app_config, resource_request_message, docker):
    docker.overrides["docker create " + f"{app_config.registry_server}/opentre/templates/{resource_request_message.name}:{resource_request_message.version}"] = \
        ShellCommandResult(1, "", "create failed")

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is False
    assert "Failed to create container" in result.message
    # no container was ever created, so there's nothing to remove
    assert not any(desc.startswith("Remove container") for desc in docker.command_descriptions())


async def test_run_container_fails_when_base_template_yaml_missing(app_config, resource_request_message, docker):
    docker.base_template_yaml = None

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is False
    assert "Could not read base template YAML" in result.message
    assert any(desc.startswith("Remove container") for desc in docker.command_descriptions())


async def test_run_container_fails_when_base_template_yaml_invalid(app_config, resource_request_message, docker):
    docker.base_template_yaml = "actions: [unterminated"

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is False
    assert "Could not parse base template YAML" in result.message


async def test_run_container_fails_when_template_yaml_missing(app_config, resource_request_message, docker):
    docker.template_yaml = None

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is False
    assert "Could not read template YAML" in result.message


async def test_run_container_fails_when_template_yaml_invalid(app_config, resource_request_message, docker):
    docker.template_yaml = "actions: [unterminated"

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is False
    assert "Could not parse template YAML" in result.message


async def test_run_container_fails_when_action_not_defined_for_template(app_config, resource_request_message, docker):
    docker.template_yaml = """
inputs: []
actions:
  - name: uninstall
    script: uninstall.sh
outputs: []
"""

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is False
    assert "Action 'install' is not defined" in result.message


async def test_run_container_fails_when_required_param_missing(app_config, resource_request_message, docker):
    docker.template_yaml = """
inputs:
  - name: a_param_nobody_provides
actions:
  - name: install
    script: install.sh
outputs: []
"""

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is False
    assert "Template declared parameters not found" in result.message
    assert any(desc.startswith("Remove container") for desc in docker.command_descriptions())


async def test_run_container_fails_when_copying_base_inputs_into_container_fails(app_config, resource_request_message, docker):
    docker.overrides[f"Copy base inputs into {docker.container_id}"] = ShellCommandResult(1, "", "disk full")

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is False
    assert "Failed to copy base inputs into container" in result.message


async def test_run_container_fails_when_copying_inputs_into_container_fails(app_config, resource_request_message, docker):
    docker.overrides[f"Copy inputs into {docker.container_id}"] = ShellCommandResult(1, "", "disk full")

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is False
    assert "Failed to copy inputs into container" in result.message


async def test_run_container_fails_when_container_exits_nonzero(app_config, resource_request_message):
    docker = FakeDockerRuntime(run_returncode=1, run_stderr="template script failed")

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is False
    assert "Container exited with code 1" in result.message
    assert "template script failed" in result.message
    assert any(desc.startswith("Remove container") for desc in docker.command_descriptions())


async def test_run_container_fails_when_declared_output_not_produced(app_config, resource_request_message, docker):
    docker.outputs_json = None  # docker cp of outputs.json will "fail" and produce no file

    result = await _run(docker, app_config, resource_request_message)

    assert result.success is False
    assert "Template declared outputs not produced: connection_uri" in result.message


async def test_run_container_always_removes_container_even_on_failure(app_config, resource_request_message):
    docker = FakeDockerRuntime(run_returncode=1)

    await _run(docker, app_config, resource_request_message)

    assert docker.calls[-1][0] == ["docker", "rm", "-f", docker.container_id]


async def test_run_template_catches_unexpected_exceptions(app_config, resource_request_message):
    async def explode(cmd, description):
        raise RuntimeError("unexpected failure")

    with patch("libraries.template_runner.run_shell_command", new=explode):
        result = await run_template(resource_request_message, app_config)

    assert result.success is False
    assert "install action failed" in result.message


# ── small helpers ────────────────────────────────────────────────────────────

@pytest.mark.parametrize("returncode, expected", [(0, True), (1, False)])
async def test_az_login(app_config, returncode, expected):
    with patch("libraries.template_runner.run_shell_command", new_callable=AsyncMock) as mock_run:
        mock_run.return_value = ShellCommandResult(returncode, "", "")
        assert await _az_login(app_config) is expected

    mock_run.assert_awaited_once_with(
        ["az", "login", "--identity", "--client-id", app_config.vmss_msi_id, "--output", "table"],
        "Azure login",
    )


@pytest.mark.parametrize("returncode, expected", [(0, True), (1, False)])
async def test_acr_login(app_config, returncode, expected):
    with patch("libraries.template_runner.run_shell_command", new_callable=AsyncMock) as mock_run:
        mock_run.return_value = ShellCommandResult(returncode, "", "")
        assert await _acr_login(app_config) is expected

    mock_run.assert_awaited_once_with(["az", "acr", "login", "--name", "myregistry"], "ACR login")


@pytest.mark.parametrize("returncode, expected", [(0, True), (1, False)])
async def test_pull_image(returncode, expected):
    with patch("libraries.template_runner.run_shell_command", new_callable=AsyncMock) as mock_run:
        mock_run.return_value = ShellCommandResult(returncode, "", "")
        assert await _pull_image("myregistry.azurecr.io/opentre/templates/foo:1.0.0") is expected


async def test_cleanup_orphaned_containers_logs_error_on_failure():
    with patch("libraries.template_runner.run_shell_command", new_callable=AsyncMock) as mock_run, \
            patch("libraries.template_runner.logger") as mock_logger:
        mock_run.return_value = ShellCommandResult(1, "", "prune failed")

        await cleanup_orphaned_containers()

    mock_logger.error.assert_called_once()
    args, _ = mock_run.call_args
    assert args[0] == ["docker", "container", "prune", "-f", "--filter", "label=opentre.invoker=true"]


async def test_cleanup_orphaned_containers_no_log_on_success():
    with patch("libraries.template_runner.run_shell_command", new_callable=AsyncMock) as mock_run, \
            patch("libraries.template_runner.logger") as mock_logger:
        mock_run.return_value = ShellCommandResult(0, "", "")

        await cleanup_orphaned_containers()

    mock_logger.error.assert_not_called()
