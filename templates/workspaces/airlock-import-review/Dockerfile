ARG BASE_IMAGE
ARG BASE_IMAGE_VER

FROM ${BASE_IMAGE}:${BASE_IMAGE_VER}

COPY --from=workspaces-base / /template/

COPY / /template/

# required to give the correct tf extension to the terraform file
COPY /terraform/import_review_resources.terraform /template/terraform/import_review_resources.tf
