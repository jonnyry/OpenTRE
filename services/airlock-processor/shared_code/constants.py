# RG
CORE_RESOURCE_GROUP_NAME = "rg-{}"
WORKSPACE_RESOURCE_GROUP_NAME = "rg-{}-ws-{}"

IMPORT_TYPE = "import"
EXPORT_TYPE = "export"

# Import
STORAGE_ACCOUNT_NAME_IMPORT_EXTERNAL = "saairlimpext"
STORAGE_ACCOUNT_NAME_IMPORT_INPROGRESS = "saairlimpinprog"
STORAGE_ACCOUNT_NAME_IMPORT_APPROVED = "saairlimpapprws"
STORAGE_ACCOUNT_NAME_IMPORT_REJECTED = "saairlimprej"
STORAGE_ACCOUNT_NAME_IMPORT_BLOCKED = "saairlimpblock"

# Export
STORAGE_ACCOUNT_NAME_EXPORT_INTERNAL = "saairlexpintws"
STORAGE_ACCOUNT_NAME_EXPORT_INPROGRESS = "saairlexpinprogws"
STORAGE_ACCOUNT_NAME_EXPORT_APPROVED = "saairlexpappr"
STORAGE_ACCOUNT_NAME_EXPORT_REJECTED = "saairlexprejws"
STORAGE_ACCOUNT_NAME_EXPORT_BLOCKED = "saairlexpblockws"

# Stages
STAGE_DRAFT = "draft"
STAGE_SUBMITTED = "submitted"
STAGE_IN_REVIEW = "in_review"
STAGE_APPROVAL_INPROGRESS = "approval_in_progress"
STAGE_APPROVED = "approved"
STAGE_REJECTION_INPROGRESS = "rejection_in_progress"
STAGE_REJECTED = "rejected"
STAGE_CANCELLED = "cancelled"
STAGE_BLOCKING_INPROGRESS = "blocking_in_progress"
STAGE_BLOCKED_BY_SCAN = "blocked_by_scan"
STAGE_FAILED = "failed"

# Messages
NO_FILES_IN_REQUEST_MESSAGE = "Request did not contain any files."
TOO_MANY_FILES_IN_REQUEST_MESSAGE = "Request contained more than 1 file."
UNKNOWN_REASON_MESSAGE = "Request failed due to an unknown reason."

# Event Grid
STEP_RESULT_EVENT_DATA_VERSION = "1.0"
DATA_DELETION_EVENT_DATA_VERSION = "1.0"

NO_THREATS = "No threats found"
