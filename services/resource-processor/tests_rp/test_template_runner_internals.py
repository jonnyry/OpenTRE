from unittest.mock import AsyncMock, patch

import pytest
from libraries.shell_helper import ShellCommandResult
from libraries.template_runner import _copy_text_from_container

pytestmark = pytest.mark.asyncio


async def test_copy_text_from_container_returns_file_contents(tmp_path):
    async def fake_run_shell_command(cmd, description):
        local_file = cmd[3]
        with open(local_file, "w") as f:
            f.write("file contents")
        return ShellCommandResult(0, "", "")

    with patch("libraries.template_runner.run_shell_command", new=fake_run_shell_command):
        result = await _copy_text_from_container("container-1", "/template/template.yaml", str(tmp_path))

    assert result == "file contents"


async def test_copy_text_from_container_returns_none_when_docker_cp_fails():
    with patch("libraries.template_runner.run_shell_command", new_callable=AsyncMock) as mock_run:
        mock_run.return_value = ShellCommandResult(1, "", "no such file")

        result = await _copy_text_from_container("container-1", "/template/template.yaml", "/does/not/matter")

    assert result is None


async def test_copy_text_from_container_returns_none_and_logs_when_local_read_fails(tmp_path):
    async def fake_run_shell_command(cmd, description):
        return ShellCommandResult(0, "", "")  # docker cp "succeeds" but never actually writes the file

    with patch("libraries.template_runner.run_shell_command", new=fake_run_shell_command), \
            patch("libraries.template_runner.logger") as mock_logger:
        result = await _copy_text_from_container("container-1", "/template/template.yaml", str(tmp_path))

    assert result is None
    mock_logger.error.assert_called_once()
