#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

source "${SCRIPT_DIR}/../common/libraries/az.sh"
source "${SCRIPT_DIR}/../common/libraries/az-pg-add-network-exception.sh"
source "${SCRIPT_DIR}/../common/libraries/bash.sh"
source "${SCRIPT_DIR}/../common/libraries/db.sh"
source "${SCRIPT_DIR}/../common/libraries/log.sh"
source "${SCRIPT_DIR}/../common/libraries/manifest.sh"

declare -A _VARS_TO_RENDER=()

# ── Main ─────────────────────────────────────────────────────────────────────

main() {

  log::banner "db/migrate-db.sh"

  bash::require_cmd az
  bash::require_cmd jq
  bash::require_cmd dbmate

  log::h1 "Loading manifest"
  manifest::load_manifest "terse"

  manifest::require_vars \
    "OPENTREID" \
    "AZURE_SUBSCRIPTION_ID" \
    "CORE_RESOURCE_GROUP_NAME" \
    "POSTGRES_SERVER_NAME" \
    "OPENTRE_DB_NAME" \
    "OPENTRE_QUEUE_DB_NAME" \
    "POSTGRES_FQDN" \
    "POSTGRES_ADMIN_GROUP_NAME" \
    "API_IDENTITY_NAME" \
    "RP_IDENTITY_NAME"

  log::h1 "Checking az cli is logged in"
  az::check_subscription "${AZURE_SUBSCRIPTION_ID}"

  log::h1 "Adding postgres network exception"
  pg::add_network_exception "${POSTGRES_SERVER_NAME}" "${CORE_RESOURCE_GROUP_NAME}" "${POSTGRES_FQDN}"

  local API_PRINCIPAL_ID
  API_PRINCIPAL_ID=$(get_principal_id "${API_IDENTITY_NAME}" "${CORE_RESOURCE_GROUP_NAME}")

  local RP_PRINCIPAL_ID
  RP_PRINCIPAL_ID=$(get_principal_id "${RP_IDENTITY_NAME}" "${CORE_RESOURCE_GROUP_NAME}")

  _VARS_TO_RENDER=(
    [API_IDENTITY_NAME]="${API_IDENTITY_NAME}"
    [API_PRINCIPAL_ID]="${API_PRINCIPAL_ID}"
    [RP_IDENTITY_NAME]="${RP_IDENTITY_NAME}"
    [RP_PRINCIPAL_ID]="${RP_PRINCIPAL_ID}"
    [OPENTRE_DB_NAME]="${OPENTRE_DB_NAME}"
    [OPENTRE_QUEUE_DB_NAME]="${OPENTRE_QUEUE_DB_NAME}"
  )

  log::h1 "Migrating database postgres"
  migrate_database "postgres" "${SCRIPT_DIR}/databases/postgres" "${POSTGRES_FQDN}" "${POSTGRES_ADMIN_GROUP_NAME}"

  log::h1 "Migrating database ${OPENTRE_DB_NAME}"
  migrate_database "${OPENTRE_DB_NAME}" "${SCRIPT_DIR}/databases/opentre" "${POSTGRES_FQDN}" "${POSTGRES_ADMIN_GROUP_NAME}"

  log::h1 "Migrating database ${OPENTRE_QUEUE_DB_NAME}"
  migrate_database "${OPENTRE_QUEUE_DB_NAME}" "${SCRIPT_DIR}/databases/opentre_queue" "${POSTGRES_FQDN}" "${POSTGRES_ADMIN_GROUP_NAME}"

  log::h1 "Done"
}

function get_principal_id() {
  local IDENTITY_NAME="${1:?IDENTITY_NAME not set}"
  local RESOURCE_GROUP_NAME="${2:?RESOURCE_GROUP_NAME not set}"

  az::run --quiet identity show --name "${IDENTITY_NAME}" --resource-group "${RESOURCE_GROUP_NAME}" --query principalId --output tsv
}

function migrate_database() {
  local DATABASE_NAME="${1:?DATABASE_NAME not set}"
  local SQL_DIRECTORY="${2:?SQL_DIRECTORY not set}"
  local POSTGRES_FQDN="${3:?POSTGRES_FQDN not set}"
  local POSTGRES_ADMIN_GROUP_NAME="${4:?POSTGRES_ADMIN_GROUP_NAME not set}"

  local RENDERED_SQL_DIR="${SQL_DIRECTORY}/rendered"

  rm -rf "${RENDERED_SQL_DIR}"
  mkdir -p "${RENDERED_SQL_DIR}"

  log::h2 "Rendering migrations"
  render_migrations "${SQL_DIRECTORY}" "${RENDERED_SQL_DIR}"

  log::h2 "Running dbmate"
  run_dbmate "${DATABASE_NAME}" "${RENDERED_SQL_DIR}" "${POSTGRES_FQDN}" "${POSTGRES_ADMIN_GROUP_NAME}"
}

function render_migrations() {
  local SQL_DIRECTORY="${1:?SQL_DIRECTORY not set}"
  local RENDERED_SQL_DIR="${2:?RENDERED_SQL_DIR not set}"

  (
    local KEY
    for KEY in "${!_VARS_TO_RENDER[@]}"; do
      export "$KEY"="${_VARS_TO_RENDER[$KEY]}"
    done

    local FILE
    for FILE in "${SQL_DIRECTORY}"/*.sql; do
      local DEST
      DEST="${RENDERED_SQL_DIR}/$(basename "$FILE")"

      log::body "Rendering $DEST"

      envsubst < "$FILE" > "$DEST"
    done
  )
}

function run_dbmate() {
  local DATABASE_NAME="${1:?DATABASE_NAME not set}"
  local RENDERED_SQL_DIR="${2:?RENDERED_SQL_DIR not set}"
  local POSTGRES_FQDN="${3:?POSTGRES_FQDN not set}"
  local POSTGRES_ADMIN_GROUP_NAME="${4:?POSTGRES_ADMIN_GROUP_NAME not set}"

  log::body "Getting Entra access token for postgres"
  local ACCESS_TOKEN
  ACCESS_TOKEN=$(az::run account get-access-token --resource-type oss-rdbms --query accessToken --output tsv)

  local DATABASE_URL
  DATABASE_URL=$(db::build_database_url "${POSTGRES_FQDN}" "${DATABASE_NAME}" "${POSTGRES_ADMIN_GROUP_NAME}" "${ACCESS_TOKEN}")
  (
    export DATABASE_URL
    dbmate --migrations-dir "${RENDERED_SQL_DIR}" --no-dump-schema migrate
  )
}

main
