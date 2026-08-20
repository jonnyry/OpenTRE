#!/bin/bash
# shellcheck disable=SC2317,SC2329  # we are invoking by name

set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# lint.sh
#
# Runs all project linters in parallel.
# Each linter's output is printed as soon as that linter finishes.
# Exits non-zero if any linter failed.
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../libraries/bash.sh"
source "${SCRIPT_DIR}/../libraries/log.sh"

REPO_ROOT="$(cd "$SCRIPT_DIR/../.." && pwd)"

declare -A JOB_NAMES
declare -A RESULTS

readonly LINTERS=(
  actionlint
  codespell
  eslint
  hadolint
  pyright
  pytest
  ruff
  shellcheck
  shell_exec_bit
  tflint
  tofu_fmt
  tofu_validate
  tsc
  yamllint
)

# ── Main ─────────────────────────────────────────────────────────────────────

function main() {

  log::banner "lint"

  WORK_DIR="$(mktemp -d)"
  bash::add_exit_trap --quiet "rm -rf $WORK_DIR"

  log::h1 "Dispatching ${#LINTERS[@]} linters\n"

  DISPATCH_START="$SECONDS"

  local LINTER_NAME
  for LINTER_NAME in "${LINTERS[@]}"; do
    echo "$LINTER_NAME"
    run_job "$LINTER_NAME"
  done

  log::h1 "Waiting for results"

  local FAILED=0
  COMPLETED_COUNT=0

  while [ "${#JOB_NAMES[@]}" -gt 0 ]; do
    local PID=""
    local STATUS=0

    wait -n -p PID || STATUS=$?

    if ! process_completed_job "$PID" "$STATUS"; then
      FAILED=1
    fi
  done

  log::h1 "Summary"
  print_summary

  exit "$FAILED"
}

function run_job() {
  local JOB_NAME="${1:?JOB_NAME not set}"

  ("lint::${JOB_NAME}") > "$WORK_DIR/$JOB_NAME.log" 2>&1 &

  local PID="$!"
  JOB_NAMES["$PID"]="$JOB_NAME"
}

function process_completed_job() {
  local PID="${1:?PID not set}"
  local STATUS="${2:?STATUS not set}"

  local NAME="${JOB_NAMES[$PID]}"
  unset "JOB_NAMES[$PID]"

  local ELAPSED=$((SECONDS - DISPATCH_START))

  COMPLETED_COUNT=$((COMPLETED_COUNT + 1))

  log::h1 "--- $NAME ($COMPLETED_COUNT of ${#LINTERS[@]}) ---"
  cat "$WORK_DIR/$NAME.log"

  if [ "$STATUS" -eq 0 ]; then
    log::bold "[PASS] in ${ELAPSED}s"
    RESULTS["$NAME"]="PASS"
  else
    log::redbold "[FAIL] in ${ELAPSED}s"
    RESULTS["$NAME"]="FAIL"
    return 1
  fi

  return 0
}

function print_summary() {
  for LINTER_NAME in "${LINTERS[@]}"; do
    if [ "${RESULTS[$LINTER_NAME]}" = "PASS" ]; then
      echo -e "$(printf '%-16s[PASS]' "$LINTER_NAME")"
    else
      log::red "$(printf '%-16s[FAIL]' "$LINTER_NAME")"
    fi
  done
}

# ── Linters ──────────────────────────────────────────────────────────────────

# eslint and tsc both call this. flock ensures only one of them actually runs
# npm ci if node_modules is missing - the other blocks on the lock, then sees
# node_modules already exists and skips it. Neither blocks the other 11 jobs.
function lint::ensure_npm_deps() {
  (
    flock -x 200
    [ -d "$REPO_ROOT/ui/app/node_modules" ] || (cd "$REPO_ROOT/ui/app" && npm ci)
  ) 200>"$WORK_DIR/npm-ci.lock"
}

function lint::actionlint() {
  actionlint
}

function lint::codespell() {
  codespell --toml "$REPO_ROOT/pyproject.toml" "$REPO_ROOT"
}

function lint::hadolint() {
  find "$REPO_ROOT" -name 'Dockerfile*' -print0 | xargs -0 hadolint
}

function lint::eslint() {
  lint::ensure_npm_deps
  cd "$REPO_ROOT/ui/app" && npm run lint
}

function lint::pyright() {
  pyright \
    "$REPO_ROOT/services/airlock-processor" \
    "$REPO_ROOT/services/resource-processor"
}

function lint::pytest() {
  local STATUS=0

  log::h2 "Testing services/airlock-processor"
  pytest -q "$REPO_ROOT/services/airlock-processor" || STATUS=1

  log::h2 "Testing services/api"
  pytest -q "$REPO_ROOT/services/api" || STATUS=1

  log::h2 "Testing services/resource-processor"
  pytest -q "$REPO_ROOT/services/resource-processor" || STATUS=1

  return "$STATUS"
}

function lint::ruff() {
  ruff check --quiet "$REPO_ROOT"
}

function lint::shellcheck() {
  find "$REPO_ROOT" -name '*.sh' -print0 | xargs -0 shellcheck -x --source-path=SCRIPTDIR --source-path=config/schema
}

function lint::shell_exec_bit() {
  "${SCRIPT_DIR}/lint-shell-exec-bit.sh"
}

function lint::tflint() {
  tflint --chdir "$REPO_ROOT" --recursive --config "$REPO_ROOT/.github/linters/.tflint.hcl"
}

function lint::tofu_fmt() {
  tofu fmt -check -diff -recursive "$REPO_ROOT"
}

function lint::tofu_validate() {
  "${SCRIPT_DIR}/tofu-validate.sh"
}

function lint::tsc() {
  lint::ensure_npm_deps
  cd "$REPO_ROOT/ui/app" && ([ -f src/config.json ] || cp src/config.source.json src/config.json) && npm run typecheck
}

function lint::yamllint() {
  yamllint -c "$REPO_ROOT/.github/linters/.yamllint.yml" "$REPO_ROOT"
}

main "$@"
