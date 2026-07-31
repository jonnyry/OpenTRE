#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# lint-shell-exec-bit.sh
#
# Checks that all .sh files tracked by git have the executable bit set.
# Exits non-zero and lists any offending files if the bit is missing.
#
# Fix missing bits with: git update-index --chmod=+x <file>
# ---------------------------------------------------------------------------

function main() {
  local MISSING
  MISSING=$(git ls-files --stage '*.sh' | grep -v '^100755' | cut -f2 || true)

  if [[ -n "$MISSING" ]]; then
    echo "ERROR: Missing executable bit on:"
    echo "  ${MISSING//$'\n'/$'\n'  }"
    echo ""
    local PREFIX="  git update-index --chmod=+x "
    echo "Fix with:"
    echo "${PREFIX}${MISSING//$'\n'/$'\n'${PREFIX}}"
    exit 1
  fi

}

main "$@"
