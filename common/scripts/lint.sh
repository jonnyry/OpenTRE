#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

# ---------------------------------------------------------------------------
# lint.sh
#
# Runs all project linters in sequence
# Fails fast on the first linter that reports an error.
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../libraries/log.sh"

log::banner "lint"

log::h1 "--- shellcheck ---"
find . -name '*.sh' -print0 | xargs -0 shellcheck -x --source-path=SCRIPTDIR
log::bold "[PASS]"

log::h1 "--- ruff ---"
ruff check --quiet .
log::bold "[PASS]"

log::h1 "--- pyright (services/resource-processor only) ---"
pyright "${SCRIPT_DIR}/../../services/resource-processor"
log::bold "[PASS]"

log::h1 "--- actionlint ---"
actionlint
log::bold "[PASS]"

log::h1 "--- hadolint ---"
find . -name 'Dockerfile*' -print0 | xargs -0 hadolint
log::bold "[PASS]"

log::h1 "--- tofu-validate ---"
"${SCRIPT_DIR}/tofu-validate.sh"
log::bold "[PASS]"

log::h1 "--- tflint ---"
tflint --recursive --config "$(pwd)/.github/linters/.tflint.hcl"
log::bold "[PASS]"

log::h1 "--- tofu-fmt ---"
tofu fmt -check -diff -recursive
log::bold "[PASS]"

log::h1 "--- eslint ---"
(cd ui/app && ([ -d node_modules ] || npm ci) && npm run lint)
log::bold "[PASS]"

log::h1 "--- tsc ---"
(cd ui/app && ([ -d node_modules ] || npm ci) && ([ -f src/config.json ] || cp src/config.source.json src/config.json) && npm run typecheck)
log::bold "[PASS]"

log::h1 "--- shell executable bit ---"
"${SCRIPT_DIR}/lint-shell-exec-bit.sh"
log::bold "[PASS]"

log::h1 "--- yamllint ---"
yamllint -d '{extends: default, ignore: "node_modules/", rules: {line-length: {max: 150}}}' .
log::bold "[PASS]"
