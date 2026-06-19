#!/bin/bash

bash::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(bash::get_script_dir)/log.sh"

#
# allows multiple commands to be registered and called on shell exit
# https://stackoverflow.com/questions/3338030/multiple-bash-traps-for-the-same-signal
#
function bash::add_exit_trap() {
  local NEW_COMMAND="$1"

  local EXISTING_COMMAND
  EXISTING_COMMAND=$(trap -p EXIT | sed "s/trap -- '\(.*\)' EXIT/\1/")

  if [[ -n "$EXISTING_COMMAND" ]]; then
    # shellcheck disable=SC2064 # we want variables to expand now
    trap "${EXISTING_COMMAND}; ${NEW_COMMAND}" EXIT
  else
    # shellcheck disable=SC2064 # we want variable to expand now
    trap "log::h1 'Running bash exit traps'; ${NEW_COMMAND}" EXIT
  fi
}

function bash::get_my_ip() {
  MY_IP=$(curl -s "ipecho.net/plain"; echo)
  echo "$MY_IP"
}
