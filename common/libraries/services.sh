#!/bin/bash

# ---------------------------------------------------------------------------
# Library: service version lookup
#
# Each service's _version.py is the single source of truth for its version.
# Both the image build (services/build-services.sh) and the core deployment
# (core/deploy-core.sh, which passes versions to OpenTofu as variables) need to
# read it, so the lookup lives here rather than being duplicated.
# ---------------------------------------------------------------------------

function services::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(services::get_script_dir)/log.sh"

_SERVICES_ROOT="$(services::get_script_dir)/../../services"


# services::get_version <service-name>
#
# <service-name> is the directory name under services/, e.g. "api",
# "airlock-processor", "resource-processor".
function services::get_version() {
  local SERVICE="${1:?SERVICE not set}"

  local VERSION_FILE="${_SERVICES_ROOT}/${SERVICE}/_version.py"

  if [[ ! -f "$VERSION_FILE" ]]; then
    log::error "Version file not found: ${VERSION_FILE}" >&2
    exit 1
  fi

  local VERSION
  VERSION=$(sed -n 's/__version__ = "\(.*\)"/\1/p' "$VERSION_FILE")

  if [[ -z "$VERSION" ]]; then
    log::error "Could not parse __version__ from ${VERSION_FILE}" >&2
    exit 1
  fi

  echo "$VERSION"
}
