#!/bin/bash

set -euo pipefail

EXCLUDE_DIR='old'
EXCLUDE_PATH="./${EXCLUDE_DIR}/*"

pass() {
    local GREEN='\033[0;32m'
    local RESET='\033[0m'
    local BOLD='\033[1m'
    
    echo -e "${GREEN}${BOLD}[PASS]${RESET}"
}

echo "--- shellcheck ---"
find . -name '*.sh' -not -path "$EXCLUDE_PATH" -print0 | xargs -0 shellcheck -x --source-path=SCRIPTDIR
pass

echo "--- ruff ---"
ruff check --quiet --exclude "$EXCLUDE_DIR" .
pass

echo "--- yamllint ---"
yamllint -d '{extends: default, rules: {line-length: {max: 120}}}' .
pass

echo "--- actionlint ---"
actionlint
pass

echo "--- hadolint ---"
find . -name 'Dockerfile*' -not -path "$EXCLUDE_PATH" -print0 | xargs -0 hadolint
pass