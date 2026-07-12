FROM debian:bookworm-slim

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# ------------------------------------------------------------------------------
# Install pre-req packages
# ------------------------------------------------------------------------------

# hadolint ignore=DL3008
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        dnsutils \
        git \
        gnupg \
        jq \
        lsb-release \
        sudo \
        unzip \
        wget \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# ------------------------------------------------------------------------------
# Add APT repositories
# ------------------------------------------------------------------------------

ARG DOCKER_REPO=bookworm
ARG AZ_REPO=bookworm

# Azure CLI
RUN mkdir -p /etc/apt/keyrings \
    && curl -sLS https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor | tee /etc/apt/keyrings/microsoft.gpg > /dev/null \
    && chmod go+r /etc/apt/keyrings/microsoft.gpg \
    && printf "Types: deb\nURIs: https://packages.microsoft.com/repos/azure-cli/\nSuites: %s\nComponents: main\nArchitectures: %s\nSigned-by: /etc/apt/keyrings/microsoft.gpg\n" "${AZ_REPO}" "$(dpkg --print-architecture)" \
        | tee /etc/apt/sources.list.d/azure-cli.sources

# OpenTofu
RUN mkdir -p /etc/apt/keyrings \
    && curl -fsSL https://get.opentofu.org/opentofu.gpg | tee /etc/apt/keyrings/opentofu.gpg > /dev/null \
    && curl -fsSL https://packages.opentofu.org/opentofu/tofu/gpgkey | gpg --no-tty --batch --dearmor -o /etc/apt/keyrings/opentofu-repo.gpg > /dev/null \
    && chmod a+r /etc/apt/keyrings/opentofu.gpg /etc/apt/keyrings/opentofu-repo.gpg \
    && printf "deb [signed-by=/etc/apt/keyrings/opentofu.gpg,/etc/apt/keyrings/opentofu-repo.gpg] https://packages.opentofu.org/opentofu/tofu/any/ any main\ndeb-src [signed-by=/etc/apt/keyrings/opentofu.gpg,/etc/apt/keyrings/opentofu-repo.gpg] https://packages.opentofu.org/opentofu/tofu/any/ any main\n" \
        | tee /etc/apt/sources.list.d/opentofu.list > /dev/null \
    && chmod a+r /etc/apt/sources.list.d/opentofu.list

# ------------------------------------------------------------------------------
# Install APT packages
# ------------------------------------------------------------------------------

ARG AZ_VER=2.88.0
ARG OPENTOFU_VER=1.12.3

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        azure-cli=${AZ_VER}-1~${AZ_REPO} \
        tofu=${OPENTOFU_VER} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# ------------------------------------------------------------------------------
# Install yq
# ------------------------------------------------------------------------------
ARG YQ_VER=v4.53.3

RUN curl -sL "https://github.com/mikefarah/yq/releases/download/${YQ_VER}/yq_linux_amd64" -o /usr/local/bin/yq \
    && chmod +x /usr/local/bin/yq

# ------------------------------------------------------------------------------
# Set up template files
# ------------------------------------------------------------------------------

COPY / /template/
COPY /template.yaml /template/template.base.yaml

RUN mkdir -p /inputs \
  && mkdir -p /outputs

# ------------------------------------------------------------------------------
# Download tofu providers
# ------------------------------------------------------------------------------

RUN /template/base/build/download-tofu-providers.sh

# ------------------------------------------------------------------------------
# Set entrypoint
# ------------------------------------------------------------------------------

ENTRYPOINT ["/template/base/run-template.sh"]
