ARG BASE_IMAGE
ARG BASE_IMAGE_VER

FROM ${BASE_IMAGE}:${BASE_IMAGE_VER}

# hadolint ignore=DL3022 # copying from a named build context not a stage
COPY --from=workspaces-base / /template/

COPY / /template/

# required to give the correct tf extension to the terraform file
COPY /terraform/locals_irr.terraform /template/terraform/locals_irr.tf
COPY /terraform/private_endpoint_irr.terraform /template/terraform/private_endpoint_irr.tf
COPY /terraform/variables_irr.terraform /template/terraform/variables_irr.tf
