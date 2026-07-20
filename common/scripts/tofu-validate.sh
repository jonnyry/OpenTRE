#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# tofu-validate.sh
#
# Runs `tofu init` and `tofu validate` against every terraform/ directory
# found in the repository. Collects all failures and reports them together
# at the end rather than stopping on the first error.
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../libraries/bash.sh"
source "${SCRIPT_DIR}/../libraries/log.sh"
source "${SCRIPT_DIR}/../libraries/tofu.sh"

REPO_ROOT="$(cd "${SCRIPT_DIR}/../../" && pwd)"
TOFU_BASE_PROVIDERS_FILENAME="providers_base.tf"
TOFU_BASE_PROVIDERS="${REPO_ROOT}/templates/base-template/terraform/${TOFU_BASE_PROVIDERS_FILENAME}"


function main() {
  export TF_REGISTRY_CLIENT_TIMEOUT="30"  # mitigate tofu init errors
  export GODEBUG="http2client=0"          # mitigate tofu init errors
  export TF_PLUGIN_CACHE_DIR="${REPO_ROOT}/.terraform_cache"
  mkdir -p "$TF_PLUGIN_CACHE_DIR"

  local FAILED=()

  local TF_DIRS
  TF_DIRS=$(find "${REPO_ROOT}" -type d -name "terraform" | sort)

  for TF_DIR in $TF_DIRS; do
    if ! validate_dir "${TF_DIR}"; then
      FAILED+=("${TF_DIR#"${REPO_ROOT}/"}")
    fi
  done

  if [[ ${#FAILED[@]} -gt 0 ]]; then
    log::h2 "--- failures ---"
    for FAILURE in "${FAILED[@]}"; do
      log::error "  ${FAILURE}"
    done
    exit 1
  fi
}

function validate_dir() {
  local TF_DIR="${1:?TF_DIR not set}"
  local REL="${TF_DIR#"${REPO_ROOT}/"}"

  rm -rf "${TF_DIR}/.terraform"

  log::h2 "--- tofu validate ${REL} ---"

  if [[ "$REL" == templates/* && "$REL" != templates/base-template/* ]]; then
    log::prop "(detected template dir, copying ${TOFU_BASE_PROVIDERS_FILENAME} to ${TF_DIR})"
    copy_providers_base "${TF_DIR}"
    bash::add_exit_trap --quiet "rm -f ${TF_DIR}/${TOFU_BASE_PROVIDERS_FILENAME}"
  fi

  if ! tofu::run -chdir="${TF_DIR}" init -upgrade -reconfigure -backend=false -input=false -no-color; then
    log::error "tofu init failed: ${REL}"
    return 1
  fi

  if ! tofu::run -chdir="${TF_DIR}" validate; then
    echo "tofu validate failed: ${REL}"
    return 1
  fi

  log::bold "tofu validate success: $REL"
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
