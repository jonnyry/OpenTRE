#!/bin/bash

_TEMPLATE_FILE="/template/template.yaml"

function template::get_runtime_image_name() {
  local RUNTIME_IMAGE_NAME

  RUNTIME_IMAGE_NAME=$(yq -r '.docker.build.runtime_image.name // ""' "${_TEMPLATE_FILE}")

  echo "${RUNTIME_IMAGE_NAME}"
}
