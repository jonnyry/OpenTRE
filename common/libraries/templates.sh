#!/bin/bash

function templates::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }

_TEMPLATE_YAML="template.yaml"
_TEMPLATE_SCHEMA_JSON="template_schema.json"
_TEMPLATES_YAML="$(templates::get_script_dir)/../../templates/templates.yaml"


function templates::get_template_name() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  if [[ ! -f "${TEMPLATE_PATH}/${_TEMPLATE_YAML}" ]]; then
    log::error "Template not found: ${TEMPLATE_PATH}/${_TEMPLATE_YAML}"
    exit 1
  fi

  yq -r '.name' "${TEMPLATE_PATH}/${_TEMPLATE_YAML}"
}

function templates::get_template_version() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  if [[ ! -f "${TEMPLATE_PATH}/${_TEMPLATE_YAML}" ]]; then
    log::error "Template not found: ${TEMPLATE_PATH}/${_TEMPLATE_YAML}"
    exit 1
  fi

  yq -r '.version' "${TEMPLATE_PATH}/${_TEMPLATE_YAML}"
}

function templates::get_template_paths() {
  local -n _OUT="${1:?OUT variable name not set}"

  if [[ ! -f "${_TEMPLATES_YAML}" ]]; then
    log::error "Templates YAML file not found: ${_TEMPLATES_YAML}"
    exit 1
  fi

  mapfile -t _OUT < <(yq -r '.templates.workspaces[], .templates.workspace-services[], .templates.shared-services[]' "${_TEMPLATES_YAML}")
}

function templates::get_base_template_path() {
  if [[ ! -f "${_TEMPLATES_YAML}" ]]; then
    log::error "Templates YAML file not found: ${_TEMPLATES_YAML}"
    exit 1
  fi

  yq -r '.templates.base-template' "${_TEMPLATES_YAML}"
}

function templates::validate_template_type() {
  local TEMPLATE_TYPE="${1:?TEMPLATE_TYPE not set}"

  local VALID_TEMPLATE_TYPES=(workspace workspace_service user_resource shared_service)

  if [[ " ${VALID_TEMPLATE_TYPES[*]} " != *" $TEMPLATE_TYPE "* ]]; then
    echo "Template type must be one of: ${VALID_TEMPLATE_TYPES[*]}, not '$TEMPLATE_TYPE'"
    exit 1
  fi
}

function templates::create_registration_template_json() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"
  local TEMPLATE_TYPE="${2:?TEMPLATE_TYPE not set}"

  local EXPLAIN_JSON
  EXPLAIN_JSON=$(templates::get_porter_explain_json "${TEMPLATE_PATH}/${_TEMPLATE_YAML}")

  local PAYLOAD
  PAYLOAD=$(echo "${EXPLAIN_JSON}" | jq \
    --slurpfile json_schema "${TEMPLATE_PATH}/${_TEMPLATE_SCHEMA_JSON}" \
    --arg template_type "${TEMPLATE_TYPE}" \
    '. + {"json_schema": $json_schema[0], "resourceType": $template_type, "current": true}')

  echo "$PAYLOAD"
}

# emulated version of the porter explain command, in order to keep our final template registration
# payload consistent with the previous version. may change in future
#
# explain_json=$(porter explain --reference "${acr_name}${acr_domain_suffix}"/"$(yq eval '.name' porter.yaml)":v"$(yq eval '.version' porter.yaml)" -o json)
#
function templates::get_porter_explain_json() {
  local TEMPLATE_FILE="${1:?TEMPLATE_FILE not set}"

  local EXPLAIN_JSON
  EXPLAIN_JSON=$(yq -o=json '{
    "name": .name,
    "description": .description,
    "version": (.version | tostring),
    "porterVersion": "",
    "parameters": [(.inputs // [])[] | .names[] | {"name": .name, "type": "string", "default": null, "applyTo": "All Actions", "description": "", "required": false, "sensitive": false}],
    "credentials": [],
    "outputs": [(.outputs // [])[] | {"name": .name, "type": "string", "applyTo": (.applyTo | join(",")), "description": ""}],
    "mixins": []
  }' "$TEMPLATE_FILE")

  echo "$EXPLAIN_JSON"
}
