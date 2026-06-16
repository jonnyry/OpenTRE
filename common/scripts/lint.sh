#!/bin/bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../libraries/log.sh"

echo "--- shellcheck ---"
find . -name '*.sh' -print0 | xargs -0 shellcheck -x --source-path=SCRIPTDIR
log::pass

echo "--- ruff ---"
ruff check --quiet .
log::pass

echo "--- yamllint ---"
yamllint -d '{extends: default, rules: {line-length: {max: 120}}}' .
log::pass

echo "--- actionlint ---"
actionlint
log::pass

echo "--- hadolint ---"
find . -name 'Dockerfile*' -print0 | xargs -0 hadolint
log::pass

echo "--- tofu-fmt ---"
tofu fmt -check -diff -recursive
log::pass

echo "--- tflint ---"
tflint --recursive
log::pass

echo "--- shell executable bit ---"
"${SCRIPT_DIR}/lint-shell-exec-bit.sh"
log::pass