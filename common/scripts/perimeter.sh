#!/bin/bash
# shellcheck disable=SC2317,SC2329  # subcommands are invoked by name

set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# perimeter.sh
#
# Explicit control of the Open TRE network perimeter.
#
#   perimeter.sh unlock  - open public network access to every resource the
#                          deploy pipeline needs to reach on its data plane
#   perimeter.sh lock    - close them all again
#   perimeter.sh status  - report the current state of each
#
# Individual deploy scripts manage their own access via
# <ns>::add_network_exception, which registers an EXIT trap to close again when
# that script finishes. That is correct for one script, but it means the state
# of the perimeter is a side effect of whichever script exited last, and an
# access window cannot span more than one script.
#
# Use unlock / lock when a single window needs to cover a whole operation - a
# full deployment, a maintenance session, or manual debugging.
#
# WARNING: unlock is deliberately broad - it opens public network access rather
# than restricting to a source IP. Always lock again when finished, and check
# with status if unsure.
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../libraries/az.sh"
source "${SCRIPT_DIR}/../libraries/az-acr-add-network-exception.sh"
source "${SCRIPT_DIR}/../libraries/az-kv-add-network-exception.sh"
source "${SCRIPT_DIR}/../libraries/az-pg-add-network-exception.sh"
source "${SCRIPT_DIR}/../libraries/az-sa-add-network-exception.sh"
source "${SCRIPT_DIR}/../libraries/bash.sh"
source "${SCRIPT_DIR}/../libraries/log.sh"
source "${SCRIPT_DIR}/../libraries/manifest.sh"

readonly _COMMANDS=("unlock" "lock" "status")

# ── Main ─────────────────────────────────────────────────────────────────────

function main() {
  local COMMAND="${1:-}"

  # Guard the empty case separately - bash::arr_contains rejects a null needle.
  if [[ -z "$COMMAND" ]] || ! bash::arr_contains "$COMMAND" "${_COMMANDS[@]}"; then
    echo "Usage: $(basename "${BASH_SOURCE[0]}") {$(
      IFS='|'; echo "${_COMMANDS[*]}"
    )}" >&2
    exit 1
  fi

  log::banner "common/scripts/perimeter.sh"

  log::h1 "Loading manifest"
  manifest::load_manifest "terse"

  manifest::require_vars \
    "AZURE_SUBSCRIPTION_ID" \
    "MGMT_STORAGE_ACCOUNT_NAME" \
    "WEB_STORAGE_ACCOUNT_NAME" \
    "CORE_KEYVAULT_NAME" \
    "ACR_NAME" \
    "POSTGRES_SERVER_NAME" \
    "CORE_RESOURCE_GROUP_NAME"

  log::h1 "Checking az cli is logged in"
  az::check_subscription "${AZURE_SUBSCRIPTION_ID}"

  "perimeter::${COMMAND}"
}

# ── Subcommands ──────────────────────────────────────────────────────────────

# The management storage account holds the OpenTofu state, so every other
# operation depends on it. Open it first and close it last.
# Every resource is attempted even if an earlier one fails, and failures are
# reported together at the end. Stopping at the first failure would leave the
# perimeter in a partial state with no status printed, which is the one situation
# where the operator most needs to see what state it is actually in.
#
# Resources that did open are deliberately left open rather than rolled back:
# opening them is what was asked for, partial access is still useful for
# retrying, and a rollback can fail too.
function perimeter::unlock() {
  log::h1 "Unlocking perimeter"

  local FAILED=()

  sa::open "$MGMT_STORAGE_ACCOUNT_NAME"                        || FAILED+=("mgmt storage ($MGMT_STORAGE_ACCOUNT_NAME)")
  kv::open "$CORE_KEYVAULT_NAME"                               || FAILED+=("core key vault ($CORE_KEYVAULT_NAME)")
  acr::open "$ACR_NAME"                                        || FAILED+=("container registry ($ACR_NAME)")
  sa::open "$WEB_STORAGE_ACCOUNT_NAME"                         || FAILED+=("web storage ($WEB_STORAGE_ACCOUNT_NAME)")
  pg::open "$POSTGRES_SERVER_NAME" "$CORE_RESOURCE_GROUP_NAME" || FAILED+=("postgres ($POSTGRES_SERVER_NAME)")

  perimeter::status
  perimeter::report_failures "open" "${FAILED[@]}" || return 1

  log::h2 "Perimeter is open. Run 'make lock' when finished."
}

# Aborting part way through a lock is worse than a failed unlock: everything
# after the failure stays open - including the management storage account and the
# core key vault - while the caller sees a non-zero exit that reads as "lock
# failed" rather than "still exposed". So every close is attempted regardless.
function perimeter::lock() {
  log::h1 "Locking perimeter"

  local FAILED=()

  pg::close "$POSTGRES_SERVER_NAME" "$CORE_RESOURCE_GROUP_NAME" || FAILED+=("postgres ($POSTGRES_SERVER_NAME)")
  sa::close "$WEB_STORAGE_ACCOUNT_NAME"                         || FAILED+=("web storage ($WEB_STORAGE_ACCOUNT_NAME)")
  acr::close "$ACR_NAME"                                        || FAILED+=("container registry ($ACR_NAME)")
  kv::close "$CORE_KEYVAULT_NAME"                               || FAILED+=("core key vault ($CORE_KEYVAULT_NAME)")
  sa::close "$MGMT_STORAGE_ACCOUNT_NAME"                        || FAILED+=("mgmt storage ($MGMT_STORAGE_ACCOUNT_NAME)")

  perimeter::status
  perimeter::report_failures "close" "${FAILED[@]}" || return 1
}

function perimeter::status() {
  log::h1 "Perimeter status"

  perimeter::print_row "Mgmt storage" "$MGMT_STORAGE_ACCOUNT_NAME" \
    "$(sa::get_state "$MGMT_STORAGE_ACCOUNT_NAME")"

  perimeter::print_row "Core key vault" "$CORE_KEYVAULT_NAME" \
    "$(kv::get_state "$CORE_KEYVAULT_NAME")"

  perimeter::print_row "Container registry" "$ACR_NAME" \
    "$(acr::get_state "$ACR_NAME")"

  perimeter::print_row "Web storage" "$WEB_STORAGE_ACCOUNT_NAME" \
    "$(sa::get_state "$WEB_STORAGE_ACCOUNT_NAME")"

  perimeter::print_row "Postgres" "$POSTGRES_SERVER_NAME" \
    "$(pg::get_state "$POSTGRES_SERVER_NAME" "$CORE_RESOURCE_GROUP_NAME")"

  echo ""
}

# ── Helpers ──────────────────────────────────────────────────────────────────

# Renders one status line. This display exists to make an accidentally-exposed
# perimeter obvious, so anything that is not demonstrably shut is highlighted:
# "open" because it is reachable, and "unknown" because the state could not be
# read and must not be allowed to read as reassuring.
function perimeter::print_row() {
  local LABEL="${1:?LABEL not set}"
  local NAME="${2:?NAME not set}"
  local STATE="${3:?STATE not set}"

  local LINE
  LINE=$(printf "  %-20s %-36s %s" "$LABEL" "$NAME" "$STATE")

  case "$STATE" in
    open)    log::red "$LINE" ;;
    unknown) log::redbold "$LINE" ;;
    *)       echo -e "$LINE" ;;
  esac
}

# Reports resources that could not be opened or closed. Returns non-zero if any
# failed, so the caller exits non-zero after the status table has been printed.
function perimeter::report_failures() {
  local ACTION="${1:?ACTION not set}"
  shift
  local FAILED=("$@")

  if [[ "${#FAILED[@]}" -eq 0 ]]; then
    return 0
  fi

  log::error "Failed to ${ACTION} ${#FAILED[@]} of 5 resources:"

  local ITEM
  for ITEM in "${FAILED[@]}"; do
    log::error "  - ${ITEM}"
  done

  log::error "The perimeter is in a partial state - see the status above."
  return 1
}

main "$@"
