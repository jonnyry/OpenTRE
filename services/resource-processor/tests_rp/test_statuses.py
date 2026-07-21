import pytest

from models import statuses


@pytest.mark.parametrize("action, expected", [
    ("install", "deploying"),
    ("uninstall", "deleting"),
    ("upgrade", "updating"),
    ("custom-action", "invoking_action"),
])
def test_in_progress_status_for(action, expected):
    assert statuses.in_progress_status_for(action) == expected


@pytest.mark.parametrize("action, success, expected", [
    ("install", True, "deployed"),
    ("install", False, "deployment_failed"),
    ("uninstall", True, "deleted"),
    ("uninstall", False, "deleting_failed"),
    ("upgrade", True, "updated"),
    ("upgrade", False, "updating_failed"),
    ("custom-action", True, "action_succeeded"),
    ("custom-action", False, "action_failed"),
])
def test_complete_status_for(action, success, expected):
    assert statuses.complete_status_for(action, success) == expected
