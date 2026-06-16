#!/bin/bash
# Checks that all .sh files tracked by git have the executable bit set.
set -euo pipefail

MISSING=$(git ls-files --stage '*.sh' | grep -v '^100755' | cut -f2 || true)

if [[ -n "$MISSING" ]]; then
  echo "ERROR: Missing executable bit on:"
  echo "  ${MISSING//$'\n'/$'\n'  }"
  echo ""
  echo "Fix with: git update-index --chmod=+x <file>"
  exit 1
fi
