#!/bin/bash

_LOG_RESET='\033[0m'
_LOG_BLUE='\033[0;34m'
_LOG_BOLD='\033[1m'
_LOG_DIM='\033[2m'
_LOG_GREEN='\033[0;32m'

echoh1()   { echo -e "\n${_LOG_BLUE}${_LOG_BOLD}> $1${_LOG_RESET}"; }
echoh2()   { echo -e "\n${_LOG_BLUE}$1${_LOG_RESET}"; }
echobody() { echo -e " $1"; }
echorun()  { echo -e " ${_LOG_DIM}> $1${_LOG_RESET}"; }
echoprop() { echo -e "${_LOG_DIM}$1${_LOG_RESET}"; }
echoskip() { echobody "$1 — already exists, skipping."; }
echopass() { echo -e "${_LOG_GREEN}${_LOG_BOLD}[PASS]${_LOG_RESET}"; }

echo_banner() {
  local subtitle="${1:-}"
  echo -e "${_LOG_BLUE}${_LOG_BOLD}"
  echo -e "  ___                   _____ ____  _____ "
  echo -e " / _ \ _ __   ___ _ __ |_   _|  _ \| ____|"
  echo -e "| | | | '_ \ / _ \ '_ \  | | | |_) |  _|  "
  echo -e "| |_| | |_) |  __/ | | | | | |  _ <| |___ "
  echo -e " \___/| .__/ \___|_| |_| |_| |_| \_\_____|"
  echo -e "      |_|"
  [[ -n "${subtitle}" ]] && echo -e "      -- ${subtitle} --"
  echo -e "${_LOG_RESET}"
}

user_confirm() {
  local PROMPT="${1:?confirm requires a prompt}"
  local REPLY
  echo ""
  read -r -p "  ${PROMPT} [y/N] " REPLY
  echo ""
  [[ "${REPLY,,}" == "y" || "${REPLY,,}" == "yes" ]]
}
