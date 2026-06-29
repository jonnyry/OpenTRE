from collections import defaultdict

RESOURCE_STATUS_DEPLOYING = "deploying"
RESOURCE_STATUS_DEPLOYED = "deployed"
RESOURCE_STATUS_DEPLOYMENT_FAILED = "deployment_failed"
RESOURCE_STATUS_DELETING = "deleting"
RESOURCE_STATUS_DELETED = "deleted"
RESOURCE_STATUS_DELETING_FAILED = "deleting_failed"
RESOURCE_STATUS_UPDATING = "updating"
RESOURCE_STATUS_UPDATED = "updated"
RESOURCE_STATUS_UPDATING_FAILED = "updating_failed"
RESOURCE_ACTION_STATUS_INVOKING = "invoking_action"
RESOURCE_ACTION_STATUS_SUCCEEDED = "action_succeeded"
RESOURCE_ACTION_STATUS_FAILED = "action_failed"


failed_status_string_for = defaultdict(lambda: RESOURCE_ACTION_STATUS_FAILED, {
    "install": RESOURCE_STATUS_DEPLOYMENT_FAILED,
    "uninstall": RESOURCE_STATUS_DELETING_FAILED,
    "upgrade": RESOURCE_STATUS_UPDATING_FAILED
})

pass_status_string_for = defaultdict(lambda: RESOURCE_ACTION_STATUS_SUCCEEDED, {
    "install": RESOURCE_STATUS_DEPLOYED,
    "uninstall": RESOURCE_STATUS_DELETED,
    "upgrade": RESOURCE_STATUS_UPDATED
})

in_progress_status_string_for = defaultdict(lambda: RESOURCE_ACTION_STATUS_INVOKING, {
    "install": RESOURCE_STATUS_DEPLOYING,
    "uninstall": RESOURCE_STATUS_DELETING,
    "upgrade": RESOURCE_STATUS_UPDATING
})

