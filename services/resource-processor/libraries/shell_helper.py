import asyncio
import logging
from dataclasses import dataclass
from libraries.logging import logger, shell_output_logger


@dataclass
class ShellCommandResult:
    returncode: int
    stdout: str
    stderr: str


async def run_shell_command(cmd: list[str], description: str) -> ShellCommandResult:

    logger.debug(f"Executing: {description}")
    logger.debug(f"Command: {' '.join(_redact_cmd(cmd))}")

    proc = await asyncio.create_subprocess_exec(
        *cmd,
        stdout=asyncio.subprocess.PIPE,
        stderr=asyncio.subprocess.PIPE,
    )
    stdout, stderr = await proc.communicate()

    stdout_text = stdout.decode() if stdout else ""
    stderr_text = stderr.decode() if stderr else ""

    if stdout:
        shell_output_logger(stdout_text, f'[STDOUT | {description}]', logging.INFO)

    if stderr:
        shell_output_logger(stderr_text, f'[STDERR | {description}]', logging.WARN)

    if proc.returncode != 0:
        logger.error(f"{description} failed with return code {proc.returncode}")
    else:
        logger.debug(f"{description} completed successfully")

    assert proc.returncode is not None

    return ShellCommandResult(
        returncode=proc.returncode,
        stdout=stdout_text,
        stderr=stderr_text,
    )


def _redact_cmd(cmd: list[str]) -> list[str]:
    redacted = []
    for arg in cmd:
        key, sep, _ = arg.partition("=")
        if sep and "SECRET" in key.upper():
            arg = f"{key}=[REDACTED]"
        redacted.append(arg)
    return redacted


