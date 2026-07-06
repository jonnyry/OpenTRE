#!/bin/bash

function docker::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(docker::get_script_dir)/log.sh"


function docker::run() {
  local QUIET=false

  if [[ "${1:-}" == "--quiet" ]]; then
    QUIET=true
    shift
  fi
  if [[ "${QUIET}" == "false" ]]; then
    log::run "docker $*" >&2
  fi

  docker "$@"
}

function docker::get_service_image_tag() {
  local ACR_FQDN="${1:?ACR_FQDN not set}"
  local SERVICE="${2:?SERVICE not set}"
  local VERSION="${3:?VERSION not set}"

  echo "${ACR_FQDN}/opentre/services/${SERVICE}:${VERSION}"
}

function docker::get_template_image_tag() {
  local ACR_FQDN="${1:?ACR_FQDN not set}"
  local TEMPLATE="${2:?TEMPLATE not set}"
  local VERSION="${3:?VERSION not set}"

  echo "${ACR_FQDN}/opentre/templates/${TEMPLATE}:${VERSION}"
}

function docker::build_image() {
  local TAG="${1:?TAG not set}"
  local CONTEXT="${2:?CONTEXT not set}"
  shift 2
  local BUILD_ARGS=("$@")

  local BUILD_ARG_FLAG=()
  local BUILD_ARG
  for BUILD_ARG in "${BUILD_ARGS[@]}"; do
    BUILD_ARG_FLAG+=(--build-arg "${BUILD_ARG}")
  done

  docker::run build \
    --build-arg BUILDKIT_DOCKERFILE_CHECK=skip=InvalidDefaultArgInFrom \
    --build-arg BUILDKIT_INLINE_CACHE=1 \
    "${BUILD_ARG_FLAG[@]}" \
    --tag "${TAG}" \
    "${CONTEXT}"
}

function docker::push_image() {
  local TAG="${1:?TAG not set}"

  local ATTEMPT=1
  local MAX_ATTEMPTS=5

  while true; do
    if docker::run push "${TAG}"; then
      return 0
    fi

    if [[ "${ATTEMPT}" -eq "${MAX_ATTEMPTS}" ]]; then
      log::error "Failed to push ${TAG} after ${ATTEMPT}/${MAX_ATTEMPTS} attempts"
      exit 1
    fi

    log::body "Push failed for ${TAG} (attempt ${ATTEMPT}/${MAX_ATTEMPTS}). Retrying in 10s..."
    sleep 10
    ((ATTEMPT++))
  done
}
