#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# check-api-health.sh
#
# This script checks if the API server endpoint /api/health is available
# (response code 200) and verifies that the response contains all services
# with OK status. Uses fixed intervals between retries with a maximum timeout
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"
source "${SCRIPT_DIR}/../common/libraries/opentre.sh"

# ── Main ─────────────────────────────────────────────────────────────────────

function main() {

  log::banner "services/check-api-health.sh"

  log::h1 "Checking API health"

  log::h1 "Loading environment variables from $(manifest::get_manifest_filename)"
  manifest::load_manifest "terse"

  local TRE_URL
  TRE_URL=$(opentre::determine_tre_url "$OPENTREID" "$AZURE_LOCATION")

  local API_RESPONSE_FILE
  API_RESPONSE_FILE="$(mktemp)"
  local MAX_TIME=420  # 7 minutes in seconds
  local CHECK_INTERVAL=10
  local ELAPSED_TIME=0
  local ATTEMPT=1
  local HTTP_CODE

  log::h1 "Check API health"

  log::body "Checking API health at ${TRE_URL}/api/health"
  log::body "Max timeout: ${MAX_TIME} seconds (7 minutes)"
  log::body "Check interval: ${CHECK_INTERVAL} seconds"

  while true; do
    HTTP_CODE=$(check_api_health "$API_RESPONSE_FILE" "$TRE_URL" "$CHECK_INTERVAL")
    log::body "Attempt $ATTEMPT: HTTP $HTTP_CODE (elapsed: ${ELAPSED_TIME}s / ${MAX_TIME}s)"

    if [[ "$HTTP_CODE" -eq 200 ]] && check_all_services_ok "$API_RESPONSE_FILE"; then
      log::body ""
      jq . "$API_RESPONSE_FILE"
      log::body ""
      log::body "*** ✅ API healthy (${ATTEMPT} attempts, ${ELAPSED_TIME}s elapsed) ***"
      rm -f "$API_RESPONSE_FILE"

      log::h1 "Done"

      return 0
    fi

    if [[ $((ELAPSED_TIME + CHECK_INTERVAL)) -ge $MAX_TIME ]]; then
      break
    fi

    log::body "Not healthy yet. Waiting ${CHECK_INTERVAL}s before retry..."
    sleep "$CHECK_INTERVAL"
    ELAPSED_TIME=$((ELAPSED_TIME + CHECK_INTERVAL))
    ATTEMPT=$((ATTEMPT + 1))
  done

  log::body ""
  log::body "*** ⚠️ API _not_ healthy ***"
  log::body "Failed after ${ELAPSED_TIME} seconds (${ATTEMPT} attempts)"
  log::body "Response:"
  jq . "$API_RESPONSE_FILE" 2>/dev/null || cat "$API_RESPONSE_FILE" 2>/dev/null || log::body "(No response captured)"
  rm -f "$API_RESPONSE_FILE"
  return 1
}

check_api_health() {
  local API_RESPONSE_FILE="${1:?API_RESPONSE_FILE not set}"
  local TRE_URL="${2:?TRE_URL not set}"
  local REQUEST_TIMEOUT="${3:?REQUEST_TIMEOUT not set}"

  local HTTP_CODE

  # curl exits non-zero on connection failures (e.g. API not up yet); fall
  # back to 000 so that's treated as "not healthy yet" and retried, rather
  # than aborting the whole script via errexit.
  HTTP_CODE=$(curl --insecure --silent --max-time "$REQUEST_TIMEOUT" \
    --output "$API_RESPONSE_FILE" --write-out "%{http_code}" \
    "${TRE_URL}/api/health") || HTTP_CODE=000
  echo "$HTTP_CODE"
}

check_all_services_ok() {
  local API_RESPONSE_FILE="${1:?API_RESPONSE_FILE not set}"

  local UNHEALTHY_COUNT
  # A jq failure (e.g. non-JSON body) means we can't confirm health, so
  # treat it as unhealthy rather than defaulting to "OK".
  UNHEALTHY_COUNT=$(jq '[.services[] | select(.status!="OK")] | length' "$API_RESPONSE_FILE" 2>/dev/null) || return 1
  [[ "$UNHEALTHY_COUNT" -eq 0 ]]
}

main "$@"
