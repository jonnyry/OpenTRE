#!/bin/bash
set -euo pipefail

pass() {
    local GREEN='\033[0;32m'
    local RESET='\033[0m'
    local BOLD='\033[1m'
    
    echo -e "${GREEN}${BOLD}[PASS]${RESET}"
}

echo "--- shellcheck ---"
find . -name '*.sh' -print0 | xargs -0 shellcheck -x --source-path=SCRIPTDIR
pass

echo "--- ruff ---"
ruff check --quiet .
pass

echo "--- yamllint ---"
yamllint -d '{extends: default, rules: {line-length: {max: 120}}}' .
pass

echo "--- actionlint ---"
actionlint
pass

echo "--- hadolint ---"
find . -name 'Dockerfile*' -print0 | xargs -0 hadolint
pass