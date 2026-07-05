#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset

echo "Starting resource processor..."
python -u resource_processor.py
