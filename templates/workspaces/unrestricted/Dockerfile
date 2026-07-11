ARG BASE_IMAGE
ARG BASE_IMAGE_VER

FROM ${BASE_IMAGE}:${BASE_IMAGE_VER}

# hadolint ignore=DL3022 # copying from a named build context not a stage
COPY --from=workspaces-base / /template/

COPY / /template/

