#!/bin/bash
set -euo pipefail

_AZURE_SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${_AZURE_SCRIPT_DIR}/logging.sh"

echo "--- shellcheck ---"
find . -name '*.sh' -print0 | xargs -0 shellcheck -x --source-path=SCRIPTDIR
echopass

echo "--- ruff ---"
ruff check --quiet .
echopass

echo "--- yamllint ---"
yamllint -d '{extends: default, rules: {line-length: {max: 120}}}' .
echopass

echo "--- actionlint ---"
actionlint
echopass

echo "--- hadolint ---"
find . -name 'Dockerfile*' -print0 | xargs -0 hadolint
echopass