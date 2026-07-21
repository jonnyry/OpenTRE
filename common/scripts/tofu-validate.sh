#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# tofu-validate.sh
#
# Runs `tofu init` and `tofu validate` against every terraform/ directory
# found in the repository, in parallel. Each directory's output is printed
# as soon as it finishes. Exits non-zero if any directory failed.
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../libraries/bash.sh"
source "${SCRIPT_DIR}/../libraries/log.sh"
source "${SCRIPT_DIR}/../libraries/tofu.sh"

REPO_ROOT="$(cd "${SCRIPT_DIR}/../../" && pwd)"
TOFU_BASE_PROVIDERS_FILENAME="providers_base.tf"
TOFU_BASE_PROVIDERS="${REPO_ROOT}/templates/base-template/terraform/${TOFU_BASE_PROVIDERS_FILENAME}"

declare -A JOB_NAMES
declare -A LOG_FILES
declare -A RESULTS

function main() {
  export TF_REGISTRY_CLIENT_TIMEOUT="30"  # mitigate tofu init errors
  export GODEBUG="http2client=0"          # mitigate tofu init errors
  export TF_PLUGIN_CACHE_DIR="${REPO_ROOT}/.terraform_cache"

  mkdir -p "$TF_PLUGIN_CACHE_DIR"

  local WORK_DIR=""
  WORK_DIR="$(mktemp -d)"
  bash::add_exit_trap --quiet "rm -rf $WORK_DIR"

  log::h2 "Searching for terraform directories"

  local TF_DIRS
  mapfile -t TF_DIRS < <(find "${REPO_ROOT}" -type d -name "terraform" | sort)

  log::h2 "Validating ${#TF_DIRS[@]} terraform directories"

  local TF_DIR
  for TF_DIR in "${TF_DIRS[@]}"; do
    echo "${TF_DIR#"${REPO_ROOT}/"}"
    run_job "$TF_DIR"
  done

  log::h2 "Waiting for tofu validate results"

  local FAILED=0

  while [ "${#JOB_NAMES[@]}" -gt 0 ]; do
    local PID=""
    local STATUS=0

    wait -n -p PID || STATUS=$?

    if ! process_completed_job "$PID" "$STATUS"; then
      FAILED=1
    fi
  done

  log::h2 "tofu validate summary"
  print_summary

  exit "$FAILED"
}

function print_summary() {
  local TF_DIR REL
  for TF_DIR in "${TF_DIRS[@]}"; do
    REL="${TF_DIR#"${REPO_ROOT}/"}"
    if [ "${RESULTS[$REL]}" = "PASS" ]; then
      echo -e "$(printf '%-56s[PASS]' "$REL")"
    else
      log::red "$(printf '%-56s[FAIL]' "$REL")"
    fi
  done
}

function run_job() {
  local TF_DIR="${1:?TF_DIR not set}"
  local REL="${TF_DIR#"${REPO_ROOT}/"}"
  local LOG_FILE="$WORK_DIR/${REL//\//_}.log"

  (validate_dir "$TF_DIR") > "$LOG_FILE" 2>&1 &

  local PID="$!"
  JOB_NAMES["$PID"]="$REL"
  LOG_FILES["$PID"]="$LOG_FILE"
}

function process_completed_job() {
  local PID="${1:?PID not set}"
  local STATUS="${2:?STATUS not set}"

  local NAME="${JOB_NAMES[$PID]}"
  local LOG_FILE="${LOG_FILES[$PID]}"
  unset "JOB_NAMES[$PID]"
  unset "LOG_FILES[$PID]"

  log::h2 "--- tofu validate $NAME ---"
  cat "$LOG_FILE"

  if [ "$STATUS" -eq 0 ]; then
    log::bold "[PASS]"
    RESULTS["$NAME"]="PASS"
  else
    log::redbold "[FAIL]"
    RESULTS["$NAME"]="FAIL"
    return 1
  fi

  return 0
}

function validate_dir() {
  local TF_DIR="${1:?TF_DIR not set}"
  local REL="${TF_DIR#"${REPO_ROOT}/"}"

  rm -rf "${TF_DIR}/.terraform"

  if [[ "$REL" == templates/* && "$REL" != templates/base-template/* ]]; then
    log::prop "(detected template dir, copying ${TOFU_BASE_PROVIDERS_FILENAME} to ${TF_DIR})"
    copy_providers_base "${TF_DIR}"
    bash::add_exit_trap --quiet "rm -f ${TF_DIR}/${TOFU_BASE_PROVIDERS_FILENAME}"
  fi

  if ! tofu::run_with_retry -chdir="${TF_DIR}" init -upgrade -reconfigure -backend=false -input=false -no-color; then
    log::error "tofu init failed: ${REL}"
    return 1
  fi

  if ! tofu::run -chdir="${TF_DIR}" validate; then
    echo "tofu validate failed: ${REL}"
    return 1
  fi
}

function copy_providers_base() {
  TF_DIR="${1:?TF_DIR not set}"

  if [[ ! -f "$TOFU_BASE_PROVIDERS" ]]; then
    echo "Error: providers_base.tf not found at $TOFU_BASE_PROVIDERS"
    exit 1
  fi

  cp "${TOFU_BASE_PROVIDERS}" "${TF_DIR}/"
}

main
