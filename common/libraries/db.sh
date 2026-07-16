#!/bin/bash

function db::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }

function db::get_latest_opentre_schema_version() {
  local OPENTRE_DIR
  OPENTRE_DIR="$(db::get_script_dir)/../../db/databases/opentre"

  basename "$(find "${OPENTRE_DIR}" -maxdepth 1 -name "*.sql" | sort | tail -1)" | cut -d'_' -f1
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
