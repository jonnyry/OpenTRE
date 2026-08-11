import asyncio
import logging
from unittest.mock import AsyncMock, patch

import pytest
from libraries.shell_helper import run_shell_command

pytestmark = pytest.mark.asyncio


def _mock_subprocess(returncode, stdout: bytes | None = b"", stderr: bytes | None = b""):
    proc_mock = AsyncMock()
    proc_mock.communicate.return_value = (stdout, stderr)
    proc_mock.returncode = returncode
    return proc_mock


@patch("libraries.shell_helper.asyncio.create_subprocess_exec", new_callable=AsyncMock)
@patch("libraries.shell_helper.shell_output_logger")
@patch("libraries.shell_helper.logger")
async def test_run_shell_command_success_logs_stdout_as_info(mock_logger, mock_shell_output_logger, mock_create_subprocess):
    mock_create_subprocess.return_value = _mock_subprocess(0, stdout=b"all good")

    result = await run_shell_command(["docker", "pull", "image"], "Pull image")

    assert result.returncode == 0
    assert result.stdout == "all good"
    assert result.stderr == ""
    mock_create_subprocess.assert_called_once_with(
        "docker", "pull", "image",
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    mock_shell_output_logger.assert_called_once_with("all good", "[STDOUT | Pull image]", logging.INFO)
    mock_logger.error.assert_not_called()


@patch("libraries.shell_helper.asyncio.create_subprocess_exec", new_callable=AsyncMock)
@patch("libraries.shell_helper.shell_output_logger")
async def test_run_shell_command_logs_stderr_as_warning(mock_shell_output_logger, mock_create_subprocess):
    mock_create_subprocess.return_value = _mock_subprocess(0, stderr=b"a warning")

    result = await run_shell_command(["docker", "pull", "image"], "Pull image")

    assert result.stderr == "a warning"
    mock_shell_output_logger.assert_called_once_with("a warning", "[STDERR | Pull image]", logging.WARN)


@patch("libraries.shell_helper.asyncio.create_subprocess_exec", new_callable=AsyncMock)
@patch("libraries.shell_helper.logger")
async def test_run_shell_command_logs_error_on_nonzero_returncode(mock_logger, mock_create_subprocess):
    mock_create_subprocess.return_value = _mock_subprocess(1, stderr=b"boom")

    result = await run_shell_command(["docker", "pull", "image"], "Pull image")

    assert result.returncode == 1
    mock_logger.error.assert_called_once_with("Pull image failed with return code 1")


@patch("libraries.shell_helper.asyncio.create_subprocess_exec", new_callable=AsyncMock)
async def test_run_shell_command_handles_empty_output(mock_create_subprocess):
    mock_create_subprocess.return_value = _mock_subprocess(0, stdout=None, stderr=None)

    result = await run_shell_command(["docker", "pull", "image"], "Pull image")

    assert result.stdout == ""
    assert result.stderr == ""


@patch("libraries.shell_helper.asyncio.create_subprocess_exec", new_callable=AsyncMock)
@patch("libraries.shell_helper.logger")
async def test_run_shell_command_redacts_secrets_in_debug_log(mock_logger, mock_create_subprocess):
    mock_create_subprocess.return_value = _mock_subprocess(0)

    await run_shell_command(["porter", "install", "--param", "arm_client_SECRET=hunter2"], "Install")

    mock_logger.debug.assert_any_call("Command: porter install --param arm_client_SECRET=[REDACTED]")
