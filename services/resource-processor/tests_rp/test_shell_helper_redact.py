import pytest

from libraries.shell_helper import _redact_cmd


@pytest.mark.parametrize("cmd, expected", [
    (["--param", "MY_SECRET=hunter2"], ["--param", "MY_SECRET=[REDACTED]"]),
    (["--param", "my_secret=hunter2"], ["--param", "my_secret=[REDACTED]"]),
    (["--param", "display_name=hunter2"], ["--param", "display_name=hunter2"]),
    (["docker", "run"], ["docker", "run"]),
])
def test_redact_cmd(cmd, expected):
    assert _redact_cmd(cmd) == expected
