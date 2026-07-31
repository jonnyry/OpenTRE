#!/bin/bash

function templates::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }

readonly _TEMPLATE_YAML="template.yaml"
readonly _TEMPLATE_SCHEMA_JSON="template_schema.json"
readonly _VALID_TEMPLATE_TYPES=(workspace workspace_service user_resource shared_service)
_TEMPLATES_YAML="$(templates::get_script_dir)/../../templates/templates.yaml"


function templates::get_template_name() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  templates::ensure_template_yaml_exists "${TEMPLATE_PATH}"

  yq -r '.name' "${TEMPLATE_PATH}/${_TEMPLATE_YAML}"
}

function templates::get_template_version() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  templates::ensure_template_yaml_exists "${TEMPLATE_PATH}"

  yq -r '.version' "${TEMPLATE_PATH}/${_TEMPLATE_YAML}"
}

function templates::get_template_type() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  templates::ensure_template_yaml_exists "${TEMPLATE_PATH}"

  local TEMPLATE_TYPE
  TEMPLATE_TYPE=$(yq -r '.templateType' "${TEMPLATE_PATH}/${_TEMPLATE_YAML}")

  templates::validate_template_type "${TEMPLATE_TYPE}"

  echo "${TEMPLATE_TYPE}"
}

function templates::get_template_workspace_service() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  templates::ensure_template_yaml_exists "${TEMPLATE_PATH}"

  yq -r '.workspaceService // ""' "${TEMPLATE_PATH}/${_TEMPLATE_YAML}"
}

function templates::get_docker_additional_context() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  templates::ensure_template_yaml_exists "${TEMPLATE_PATH}"

  local CONTEXT_NAME
  local CONTEXT_PATH

  CONTEXT_NAME=$(yq -r '.docker.build.additional_context.name // ""' "${TEMPLATE_PATH}/${_TEMPLATE_YAML}")
  CONTEXT_PATH=$(yq -r '.docker.build.additional_context.context // ""' "${TEMPLATE_PATH}/${_TEMPLATE_YAML}")

  if [[ -n "${CONTEXT_NAME}" && -n "${CONTEXT_PATH}" ]]; then
    CONTEXT_PATH=$(realpath "${TEMPLATE_PATH}/${CONTEXT_PATH}")
    echo "${CONTEXT_NAME}=${CONTEXT_PATH}"
  fi
}

function templates::does_runtime_image_require_import() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  templates::ensure_template_yaml_exists "${TEMPLATE_PATH}"

  local result
  result="$(yq '.docker.build.runtime_image // {} | has("import")' "${TEMPLATE_PATH}/${_TEMPLATE_YAML}")" || return 2

  [[ "${result}" == "true" ]]
}

function templates::get_runtime_image_import_source() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  templates::ensure_template_yaml_exists "${TEMPLATE_PATH}"

  yq -r '.docker.build.runtime_image.import.source // ""' "${TEMPLATE_PATH}/${_TEMPLATE_YAML}"
}

function templates::get_runtime_image_import_tag() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  templates::ensure_template_yaml_exists "${TEMPLATE_PATH}"

  yq -r '.docker.build.runtime_image.import.tag // ""' "${TEMPLATE_PATH}/${_TEMPLATE_YAML}"
}


function templates::get_runtime_image_name() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  templates::ensure_template_yaml_exists "${TEMPLATE_PATH}"

  yq -r '.docker.build.runtime_image.name // ""' "${TEMPLATE_PATH}/${_TEMPLATE_YAML}"
}

function templates::get_runtime_image_dockerfile() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  templates::ensure_template_yaml_exists "${TEMPLATE_PATH}"

  yq -r '.docker.build.runtime_image.dockerfile // ""' "${TEMPLATE_PATH}/${_TEMPLATE_YAML}"
}

function templates::get_runtime_image_context() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  templates::ensure_template_yaml_exists "${TEMPLATE_PATH}"

  yq -r '.docker.build.runtime_image.context // ""' "${TEMPLATE_PATH}/${_TEMPLATE_YAML}"
}

function templates::get_runtime_image_version_file() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  templates::ensure_template_yaml_exists "${TEMPLATE_PATH}"

  yq -r '.docker.build.runtime_image.version_file // ""' "${TEMPLATE_PATH}/${_TEMPLATE_YAML}"
}

function templates::ensure_template_yaml_exists() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  if [[ ! -f "${TEMPLATE_PATH}/${_TEMPLATE_YAML}" ]]; then
    log::error "Template not found: ${TEMPLATE_PATH}/${_TEMPLATE_YAML}" >&2;
    exit 1
  fi
}

function templates::ensure_template_schema_json_exists() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  if [[ ! -f "${TEMPLATE_PATH}/${_TEMPLATE_SCHEMA_JSON}" ]]; then
    log::error "Template schema not found: ${TEMPLATE_PATH}/${_TEMPLATE_SCHEMA_JSON}" >&2;
    exit 1
  fi
}

function templates::validate_template_type() {
  local TEMPLATE_TYPE="${1:?TEMPLATE_TYPE not set}"

  if [[ " ${_VALID_TEMPLATE_TYPES[*]} " != *" $TEMPLATE_TYPE "* ]]; then
    echo "Template type must be one of: ${_VALID_TEMPLATE_TYPES[*]}, not '$TEMPLATE_TYPE'" >&2;
    exit 1
  fi
}

function templates::ensure_templates_yaml_exists() {
  if [[ ! -f "${_TEMPLATES_YAML}" ]]; then
    log::error "Templates YAML file not found: ${_TEMPLATES_YAML}" >&2;
    exit 1
  fi
}

function templates::get_template_paths() {
  local -n _OUT="${1:?OUT variable name not set}"

  templates::ensure_templates_yaml_exists

  mapfile -t _OUT < <(yq -r '.templates.workspaces[], .templates.workspace-services[], .templates.shared-services[], .templates.user-resources[]' "${_TEMPLATES_YAML}")
}

function templates::get_base_template_path() {
  templates::ensure_templates_yaml_exists

  yq -r '.templates.base-template' "${_TEMPLATES_YAML}"
}

function templates::is_valid_template_path() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"

  local TEMPLATE_PATHS
  templates::get_template_paths TEMPLATE_PATHS

  [[ " ${TEMPLATE_PATHS[*]} " == *" ${TEMPLATE_PATH} "* ]]
}

function templates::create_registration_template_json() {
  local TEMPLATE_PATH="${1:?TEMPLATE_PATH not set}"
  local TEMPLATE_TYPE="${2:?TEMPLATE_TYPE not set}"

  templates::ensure_template_yaml_exists "${TEMPLATE_PATH}"
  templates::ensure_template_schema_json_exists "${TEMPLATE_PATH}"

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
  EXPLAIN_JSON=$(yq -o=json '.' "$TEMPLATE_FILE" | jq '{
    "name": .name,
    "description": .description,
    "version": (.version | tostring),
    "porterVersion": "",
    "parameters": [(.inputs // [])[] | {"name": .name, "type": "string", "default": null, "applyTo": "All Actions", "description": "", "required": false, "sensitive": false}],
    "credentials": [],
    "outputs": [(.outputs // [])[] | {"name": .name, "type": "string", "applyTo": (.applyTo | join(",")), "description": ""}],
    "mixins": [],
    "customActions": [(.actions // [])[] | select(.name | test("^(install|upgrade|uninstall)$") | not) | {"name": .name, "description": ""}]
  }')

  echo "$EXPLAIN_JSON"
}
