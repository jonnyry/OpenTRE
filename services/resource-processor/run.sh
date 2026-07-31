#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

echo "Starting resource processor..."
python -u resource_processor.py
