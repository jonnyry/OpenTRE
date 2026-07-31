_FAILED_STATUS_FOR = {
    "install": "deployment_failed",
    "uninstall": "deleting_failed",
    "upgrade": "updating_failed"
}

_PASS_STATUS_FOR = {
    "install": "deployed",
    "uninstall": "deleted",
    "upgrade": "updated"
}

_IN_PROGRESS_STATUS_FOR = {
    "install": "deploying",
    "uninstall": "deleting",
    "upgrade": "updating"
}


def complete_status_for(action: str, success: bool) -> str:
    if success:
        return _PASS_STATUS_FOR.get(action, "action_succeeded")
    return _FAILED_STATUS_FOR.get(action, "action_failed")


def in_progress_status_for(action: str) -> str:
    return _IN_PROGRESS_STATUS_FOR.get(action, "invoking_action")
