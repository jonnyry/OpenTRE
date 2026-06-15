#!/bin/bash

RESET='\033[0m'
BLUE='\033[0;34m'
BOLD='\033[1m'
DIM='\033[2m'

echoh1()   { echo -e "\n${BLUE}${BOLD}> $1${RESET}"; }
echoh2()   { echo -e "\n${BLUE}$1${RESET}"; }
echobody() { echo -e " $1"; }
echorun()  { echo -e " ${DIM}> $1${RESET}"; }
echoskip() { echobody "$1 — already exists, skipping."; }

echo_banner() {
  local subtitle="${1:-}"
  echo -e "${BLUE}${BOLD}"
  echo -e "  ___                   _____ ____  _____ "
  echo -e " / _ \ _ __   ___ _ __ |_   _|  _ \| ____|"
  echo -e "| | | | '_ \ / _ \ '_ \  | | | |_) |  _|  "
  echo -e "| |_| | |_) |  __/ | | | | | |  _ <| |___ "
  echo -e " \___/| .__/ \___|_| |_| |_| |_| \_\_____|"
  echo -e "      |_|"
  [[ -n "${subtitle}" ]] && echo -e "      -- ${subtitle} --"
  echo -e "${RESET}"
}
