#!/bin/bash

function db::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(db::get_script_dir)/log.sh"

function db::get_latest_schema_version() {
  local DATABASE_NAME="${1:?DATABASE_NAME not set}"

  local DATABASE_DIR
  DATABASE_DIR="$(realpath "$(db::get_script_dir)/../../db/databases/${DATABASE_NAME}")"

  if [[ ! -d "${DATABASE_DIR}" ]]; then
    log::error "Could not find database directory '${DATABASE_DIR}'" >&2
    return 1
  fi

  local VERSION
  VERSION=$(basename "$(find "${DATABASE_DIR}" -maxdepth 1 -name "*.sql" | sort | tail -1)" | cut -d'_' -f1)

  if [[ ! "${VERSION}" =~ ^[0-9]{5}$ ]]; then
    log::error "Could not retrieve db schema version from '${DATABASE_DIR}', value retrieved: '${VERSION}'" >&2
    return 1
  fi

  echo "${VERSION}"
}

function db::build_database_url() {
  local POSTGRES_FQDN="${1:?POSTGRES_FQDN not set}"
  local DATABASE_NAME="${2:?DATABASE_NAME not set}"
  local USER="${3:?USER not set}"
  local PASSWORD="${4:?PASSWORD not set}"

  local USER_ENC PASSWORD_ENC
  USER_ENC=$(jq -rn --arg v "${USER}" '$v | @uri')
  PASSWORD_ENC=$(jq -rn --arg v "${PASSWORD}" '$v | @uri')

  echo "postgres://${USER_ENC}:${PASSWORD_ENC}@${POSTGRES_FQDN}:5432/${DATABASE_NAME}?sslmode=require"
}
