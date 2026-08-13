#!/bin/bash

# 1. Remove any previously run failed flag
# 2. Run pytest, but capture the exit code so we always succeed
# 3. Output a file if the tests are not successful.
rm -f ../test-results/pytest_resource_processor*
mkdir -p ../test-results

if ! python -m pytest --junit-xml ../test-results/pytest_resource_processor_unit.xml; then
  touch ../test-results/pytest_resource_processor_unit_failed
fi
