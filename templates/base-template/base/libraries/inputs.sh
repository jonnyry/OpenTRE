#!/bin/bash

_BASE_INPUTS_FILE="/inputs/inputs.base.json"
_INPUTS_FILE="/inputs/inputs.json"


function inputs::print_base_inputs() {
  echo -e "\n  ${_BASE_INPUTS_FILE}:"
}


function inputs::check_inputs_exist() {
  if [[ ! -f "${_INPUTS_FILE}" ]]; then
    echo "Error: Inputs file ${_INPUTS_FILE} does not exist."
    exit 1
  fi
}

function inputs::check_base_inputs_exist() {
  if [[ ! -f "${_BASE_INPUTS_FILE}" ]]; then
    echo "Error: Base inputs file ${_BASE_INPUTS_FILE} does not exist."
    exit 1
  fi
}

function inputs::inject_inputs_as_tf_vars() {
  inputs::check_inputs_exist

  local KEY
  while IFS= read -r KEY; do
    local VALUE
    # each value keeps its real JSON type (string/bool/number/list/object) straight out of
    # inputs.json - Terraform parses it natively for any variable not typed exactly `string`,
    # and jq -r unwraps a JSON string to its raw text for those that are.
    VALUE=$(jq -r --arg key "${KEY}" '.[$key]' "${_INPUTS_FILE}")
    export "TF_VAR_${KEY}=${VALUE}"
  done < <(jq -r 'keys[]' "${_INPUTS_FILE}")
}

function inputs::get_base_var() {
  local KEY="${1:?KEY not set}"

  inputs::_get_var_aux "${KEY}" "${_BASE_INPUTS_FILE}"
}

function inputs::get_var() {
  local KEY="${1:?KEY not set}"

  inputs::_get_var_aux "${KEY}" "${_INPUTS_FILE}"
}

function inputs::_get_var_aux() {
  local KEY="${1:?KEY not set}"
  local INPUTS_FILE="${2:?INPUTS_FILE not set}"

  if [[ ! -f "${INPUTS_FILE}" ]]; then
    echo "Error: Inputs file ${INPUTS_FILE} does not exist."
    exit 1
  fi

  if ! jq -e --arg key "${KEY}" 'has($key)' "${INPUTS_FILE}" > /dev/null; then
    echo "Error: Input '${KEY}' not found in ${INPUTS_FILE}." >&2
    exit 1
  fi

  local VALUE
  VALUE=$(jq -r --arg key "${KEY}" '.[$key]' "${INPUTS_FILE}")

  if [[ -z "${VALUE}" ]]; then
    echo "Error: Input '${KEY}' has empty value in ${INPUTS_FILE}." >&2
    exit 1
  fi

  echo "${VALUE}"
  return 0
}
