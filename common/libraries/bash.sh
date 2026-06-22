#!/bin/bash

bash::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(bash::get_script_dir)/log.sh"

_EXIT_TRAP_COMMANDS=()

function bash::add_exit_trap() {
  _EXIT_TRAP_COMMANDS+=("$1")
  trap _bash_run_exit_traps EXIT
}

function _bash_run_exit_traps() {
  log::h1 'Running bash exit traps'
  for cmd in "${_EXIT_TRAP_COMMANDS[@]}"; do
    eval "$cmd"
  done
}

function bash::get_my_ip() {
  MY_IP=$(curl -s "ipecho.net/plain"; echo)
  echo "$MY_IP"
}
