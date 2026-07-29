#!/bin/bash

function bash::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(bash::get_script_dir)/log.sh"

_EXIT_TRAP_COMMANDS=()
_EXIT_TRAP_QUIET=false
_EXIT_TRAP_OWNER_PID=""

function bash::add_exit_trap() {
  if [[ "$1" == "--quiet" ]]; then
    _EXIT_TRAP_QUIET=true
    shift
  fi

  # A forked subshell inherits a copy-on-write snapshot of these globals,
  # including any commands its parent already registered. If we didn't
  # reset here, the first call in the subshell would activate the EXIT
  # trap for the subshell's own process (see bash's trap semantics) and,
  # on exit, replay every inherited command too - e.g. deleting a shared
  # work dir the parent set up, out from under sibling subshells still
  # running. $BASHPID (the real current process ID) differs from $$
  # (fixed to the top-level shell) inside a subshell, so it tells us
  # whether these globals belong to us or were merely inherited.
  if [[ "$_EXIT_TRAP_OWNER_PID" != "$BASHPID" ]]; then
    _EXIT_TRAP_COMMANDS=()
    _EXIT_TRAP_OWNER_PID="$BASHPID"
  fi

  _EXIT_TRAP_COMMANDS+=("$1")
  trap _bash_run_exit_traps EXIT
}

function _bash_run_exit_traps() {
  if [ "$_EXIT_TRAP_QUIET" != true ]; then
    log::h1 'Running bash exit traps'
  fi

  for cmd in "${_EXIT_TRAP_COMMANDS[@]}"; do
    eval "$cmd"
  done
}

function bash::get_my_ip() {
  MY_IP=$(curl -s "ipecho.net/plain"; echo)
  echo "$MY_IP"
}

function bash::get_uuid() {
  cat /proc/sys/kernel/random/uuid
}

function bash::require_cmd() {
  local CMD_NAME="${1:?CMD_NAME not set}"

  command -v "$CMD_NAME" &>/dev/null || die "'$CMD_NAME' is required but not installed."
}

function bash::arr_contains() {
  local NEEDLE="${1:?NEEDLE not set}"
  shift
  local HAYSTACK=("$@")

  local ITEM
  for ITEM in "${HAYSTACK[@]}"; do
      [[ "$ITEM" == "$NEEDLE" ]] && return 0
  done
  return 1
}

function bash::arr_to_csv() {
  local ARR=("$@")
  local CSV

  CSV=$(printf ", %s" "${ARR[@]}")
  echo "${CSV:2}"
}

function bash::parse_output() {
  local KEY="${1:?KEY not set}"
  local OUTPUT="${2:?OUTPUT not set}"
  local REQUIRE_VALUE="${3:-false}"

  local VALUE
  VALUE=$(grep "^${KEY}=" <<< "$OUTPUT" | cut -d'=' -f2- | tr -d '"')

  if [[ ! "$OUTPUT" =~ (^|$'\n')"${KEY}"= ]]; then
    echo "parse_output: key '${KEY}' not found" >&2
    exit 1
  fi

  if [[ "$REQUIRE_VALUE" == "true" && -z "$VALUE" ]]; then
    echo "parse_output: key '${KEY}' was found but has an empty value" >&2
    exit 1
  fi

  echo "$VALUE"
}
