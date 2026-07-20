#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# lint.sh
#
# Runs all project linters in sequence
# Fails fast on the first linter that reports an error.
# ---------------------------------------------------------------------------

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
source "${SCRIPT_DIR}/../libraries/log.sh"

log::banner "lint"

log::h1 "--- shellcheck ---"
find "$REPO_ROOT" -name '*.sh' -print0 | xargs -0 shellcheck -x --source-path=SCRIPTDIR
log::bold "[PASS]"

log::h1 "--- shell executable bit ---"
"${SCRIPT_DIR}/lint-shell-exec-bit.sh"
log::bold "[PASS]"

log::h1 "--- yamllint ---"
yamllint -c "$REPO_ROOT/.github/linters/.yamllint.yml" "$REPO_ROOT"
log::bold "[PASS]"

log::h1 "--- codespell ---"
codespell --config "$REPO_ROOT/.github/linters/.codespellrc" "$REPO_ROOT"
log::bold "[PASS]"

log::h1 "--- ruff ---"
ruff check --quiet "$REPO_ROOT"
log::bold "[PASS]"

log::h1 "--- pyright (services/resource-processor only) ---"
pyright "$REPO_ROOT/services/resource-processor"
log::bold "[PASS]"

log::h1 "--- actionlint ---"
actionlint
log::bold "[PASS]"

log::h1 "--- hadolint ---"
find "$REPO_ROOT" -name 'Dockerfile*' -print0 | xargs -0 hadolint
log::bold "[PASS]"

log::h1 "--- tofu-validate ---"
"${SCRIPT_DIR}/tofu-validate.sh"
log::bold "[PASS]"

log::h1 "--- tflint ---"
tflint --chdir "$REPO_ROOT" --recursive --config "$REPO_ROOT/.github/linters/.tflint.hcl"
log::bold "[PASS]"

log::h1 "--- tofu-fmt ---"
tofu fmt -check -diff -recursive "$REPO_ROOT"
log::bold "[PASS]"

log::h1 "--- eslint ---"
(cd "$REPO_ROOT/ui/app" && ([ -d node_modules ] || npm ci) && npm run lint)
log::bold "[PASS]"

log::h1 "--- tsc ---"
(cd "$REPO_ROOT/ui/app" && ([ -d node_modules ] || npm ci) && ([ -f src/config.json ] || cp src/config.source.json src/config.json) && npm run typecheck)
log::bold "[PASS]"

