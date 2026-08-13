#!/bin/bash

_LOG_RESET='\033[0m'
_LOG_BLUE='\033[0;34m'
_LOG_BOLD='\033[1m'
_LOG_GREEN='\033[0;32m'
_LOG_RED='\033[0;31m'
_LOG_DIM='\033[2m'

function log::h1()      { echo -e "\n${_LOG_BLUE}${_LOG_BOLD}$1${_LOG_RESET}"; }
function log::h2()      { echo -e "\n${_LOG_BLUE}$1${_LOG_RESET}"; }
function log::body()    { echo -e " $1"; }
function log::run()     { echo -e " ${_LOG_DIM}> $1${_LOG_RESET}"; }
function log::prop()    { echo -e "${_LOG_DIM}$1${_LOG_RESET}"; }
function log::skip()    { log::body "$1 — already exists, skipping."; }
function log::bold()    { echo -e "${_LOG_BOLD}$1${_LOG_RESET}"; }
function log::red()       { echo -e "${_LOG_RED}$1${_LOG_RESET}"; }
function log::redbold()   { echo -e "${_LOG_RED}${_LOG_BOLD}$1${_LOG_RESET}"; }
function log::greenbold() { echo -e "${_LOG_GREEN}${_LOG_BOLD}$1${_LOG_RESET}"; }
function log::bluebold()  { echo -e "${_LOG_BLUE}${_LOG_BOLD}$1${_LOG_RESET}"; }
function log::error()     { log::red "$1"; }

function log::banner() {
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

function log::user_confirm() {
  local PROMPT="${1:?confirm requires a prompt}"
  local REPLY
  echo ""
  read -r -p "  ${PROMPT} [y/N] " REPLY
  echo ""
  [[ "${REPLY,,}" == "y" || "${REPLY,,}" == "yes" ]]
}
