#!/bin/bash

_BASE_INPUTS_FILE="/inputs/inputs.base.env"
_INPUTS_FILE="/inputs/inputs.env"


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

  while IFS= read -r LINE || [[ -n "${LINE}" ]]; do
    [[ -z "${LINE}" ]] && continue
    if [[ "${LINE}" == *=* ]]; then
      local KEY="${LINE%%=*}"
      local VALUE="${LINE#*=}"
      export "TF_VAR_${KEY}=${VALUE}"
    fi
  done < "${_INPUTS_FILE}"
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

  local LINE
  local VALUE
  local FOUND=false

  while IFS= read -r LINE || [[ -n "${LINE}" ]]; do
    [[ -z "${LINE}" ]] && continue
    if [[ "${LINE%%=*}" == "${KEY}" ]]; then
      VALUE="${LINE#*=}"
      FOUND=true
      break
    fi
  done < "${INPUTS_FILE}"

  if [[ "${FOUND}" == false ]]; then
    echo "Error: Input '${KEY}' not found in ${INPUTS_FILE}." >&2
    exit 1
  fi

  if [[ -z "${VALUE}" ]]; then
    echo "Error: Input '${KEY}' has empty value in ${INPUTS_FILE}." >&2
    exit 1
  fi

  echo "${VALUE}"
  return 0
}
