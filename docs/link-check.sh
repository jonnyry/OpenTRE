#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../common/libraries/log.sh"

readonly EXCLUDED=(
  "github.com/jonnyry/OpenTRE"
)

readonly USER_AGENT="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/114.0.0.0 Safari/537.36"

# ── Main ─────────────────────────────────────────────────────────────────────

function main() {

  log::banner "docs/link-check.sh"

  command -v lychee >/dev/null || {
    log::error "lychee is not installed"
    exit 1
  }

  local EXCLUDE_ARGS=()
  local PATTERN
  for PATTERN in "${EXCLUDED[@]}"; do
    EXCLUDE_ARGS+=(--exclude "${PATTERN}")
  done

  local PAGE_URLS=()
  mapfile -t PAGE_URLS < <(
    hugo list all --source "${SCRIPT_DIR}" \
      | python3 -c "
import csv, sys
for row in csv.DictReader(sys.stdin):
    print(row['permalink'])
"
  )

  for PAGE_URL in "${PAGE_URLS[@]}"; do
    log::h1 "Checking ${PAGE_URL}"

    lychee -vv --no-progress --max-concurrency 3 "${EXCLUDE_ARGS[@]}" --user-agent "${USER_AGENT}" "${PAGE_URL}"
  done

  log::h1 "Done"
}

main

