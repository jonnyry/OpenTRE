FROM mcr.microsoft.com/devcontainers/base:debian-12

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
        iputils-ping \
        jq \
        lsb-release \
        postgresql-client \
        python3 \
        python3-pip \
        python3.11-venv \
        shellcheck \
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
ARG NODE_REPO=node_24.x

# Azure CLI
RUN mkdir -p /etc/apt/keyrings \
    && curl -sLS https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor | tee /etc/apt/keyrings/microsoft.gpg > /dev/null \
    && chmod go+r /etc/apt/keyrings/microsoft.gpg \
    && printf "Types: deb\nURIs: https://packages.microsoft.com/repos/azure-cli/\nSuites: %s\nComponents: main\nArchitectures: %s\nSigned-by: /etc/apt/keyrings/microsoft.gpg\n" "${AZ_REPO}" "$(dpkg --print-architecture)" \
        | tee /etc/apt/sources.list.d/azure-cli.sources

# Docker CLI
RUN mkdir -p /etc/apt/keyrings \
    && curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg \
    && chmod a+r /etc/apt/keyrings/docker.gpg \
    && printf "Types: deb\nURIs: https://download.docker.com/linux/debian\nSuites: %s\nComponents: stable\nArchitectures: %s\nSigned-by: /etc/apt/keyrings/docker.gpg\n" "${DOCKER_REPO}" "$(dpkg --print-architecture)" \
        | tee /etc/apt/sources.list.d/docker.sources

# OpenTofu
RUN mkdir -p /etc/apt/keyrings \
    && curl -fsSL https://get.opentofu.org/opentofu.gpg | tee /etc/apt/keyrings/opentofu.gpg > /dev/null \
    && curl -fsSL https://packages.opentofu.org/opentofu/tofu/gpgkey | gpg --no-tty --batch --dearmor -o /etc/apt/keyrings/opentofu-repo.gpg > /dev/null \
    && chmod a+r /etc/apt/keyrings/opentofu.gpg /etc/apt/keyrings/opentofu-repo.gpg \
    && printf "deb [signed-by=/etc/apt/keyrings/opentofu.gpg,/etc/apt/keyrings/opentofu-repo.gpg] https://packages.opentofu.org/opentofu/tofu/any/ any main\ndeb-src [signed-by=/etc/apt/keyrings/opentofu.gpg,/etc/apt/keyrings/opentofu-repo.gpg] https://packages.opentofu.org/opentofu/tofu/any/ any main\n" \
        | tee /etc/apt/sources.list.d/opentofu.list > /dev/null \
    && chmod a+r /etc/apt/sources.list.d/opentofu.list

# Node
RUN mkdir -p /etc/apt/keyrings \
    && curl -fsSL https://deb.nodesource.com/gpgkey/nodesource-repo.gpg.key | gpg --dearmor -o /etc/apt/keyrings/nodesource.gpg \
    && chmod a+r /etc/apt/keyrings/nodesource.gpg \
    && echo "deb [signed-by=/etc/apt/keyrings/nodesource.gpg] https://deb.nodesource.com/${NODE_REPO} nodistro main" > /etc/apt/sources.list.d/nodesource.list

# ------------------------------------------------------------------------------
# Install APT packages
# ------------------------------------------------------------------------------

ARG AZ_VER=2.88.0
ARG OPENTOFU_VER=1.12.3
ARG DOCKER_CE_CLI_VER="5:29.6.1-1~debian.12~bookworm"
ARG DOCKER_BUILDX_PLUGIN_VER="0.35.0-1~debian.12~bookworm"
ARG DOCKER_COMPOSE_PLUGIN_VER="5.3.1-1~debian.12~bookworm"
ARG NODE_VER="24.18.0-1nodesource1"

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        azure-cli=${AZ_VER}-1~${AZ_REPO} \
        tofu=${OPENTOFU_VER} \
        docker-ce-cli=${DOCKER_CE_CLI_VER} \
        docker-buildx-plugin=${DOCKER_BUILDX_PLUGIN_VER} \
        docker-compose-plugin=${DOCKER_COMPOSE_PLUGIN_VER} \
        nodejs=${NODE_VER} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# ------------------------------------------------------------------------------
# Install dbmate
# ------------------------------------------------------------------------------

ARG DBMATE_VER=2.34.1

RUN curl -sL "https://github.com/amacneil/dbmate/releases/download/v${DBMATE_VER}/dbmate-linux-amd64" \
    -o /usr/local/bin/dbmate \
    && chmod +x /usr/local/bin/dbmate

# ------------------------------------------------------------------------------
# Install gh cli
# ------------------------------------------------------------------------------

ARG GH_VER=2.96.0

RUN curl -sL "https://github.com/cli/cli/releases/download/v${GH_VER}/gh_${GH_VER}_linux_amd64.tar.gz" \
    | tar -xz -C /usr/local/bin --strip-components=2 "gh_${GH_VER}_linux_amd64/bin/gh"

# ------------------------------------------------------------------------------
# Install yq
# ------------------------------------------------------------------------------

ARG YQ_VER=4.53.3

RUN curl -sL "https://github.com/mikefarah/yq/releases/download/v${YQ_VER}/yq_linux_amd64" -o /usr/local/bin/yq \
    && chmod +x /usr/local/bin/yq

# ------------------------------------------------------------------------------
# Install actionlint
# ------------------------------------------------------------------------------

ARG ACTIONLINT_VER=1.7.12

RUN curl -sL "https://github.com/rhysd/actionlint/releases/download/v${ACTIONLINT_VER}/actionlint_${ACTIONLINT_VER}_linux_amd64.tar.gz" \
    | tar -xz -C /usr/local/bin actionlint

# ------------------------------------------------------------------------------
# Install hadolint
# ------------------------------------------------------------------------------

ARG HADOLINT_VER=2.14.0

RUN curl -sL "https://github.com/hadolint/hadolint/releases/download/v${HADOLINT_VER}/hadolint-Linux-x86_64" \
    -o /usr/local/bin/hadolint \
    && chmod +x /usr/local/bin/hadolint

# ------------------------------------------------------------------------------
# Install tflint
# ------------------------------------------------------------------------------

ARG TFLINT_VER=0.63.1

RUN curl -sL "https://github.com/terraform-linters/tflint/releases/download/v${TFLINT_VER}/tflint_linux_amd64.zip" \
    -o /tmp/tflint.zip \
    && unzip /tmp/tflint.zip tflint -d /usr/local/bin \
    && rm /tmp/tflint.zip

# ------------------------------------------------------------------------------
# Install hugo
# ------------------------------------------------------------------------------

ARG HUGO_VERSION=0.164.0

RUN curl -L https://github.com/gohugoio/hugo/releases/download/v${HUGO_VERSION}/hugo_extended_${HUGO_VERSION}_linux-amd64.deb -o /tmp/hugo.deb \
    && apt-get update \
    && apt-get install -y --no-install-recommends /tmp/hugo.deb \
    && apt-get clean \
    && rm /tmp/hugo.deb \
    && rm -rf /var/lib/apt/lists/*

# ------------------------------------------------------------------------------
# Install lychee
# ------------------------------------------------------------------------------

ARG LYCHEE_VERSION=0.24.2

RUN curl -sL "https://github.com/lycheeverse/lychee/releases/download/lychee-v${LYCHEE_VERSION}/lychee-x86_64-unknown-linux-musl.tar.gz" \
    -o /tmp/lychee.tar.gz \
    && tar -xzf /tmp/lychee.tar.gz -C /tmp \
    && mv /tmp/lychee-x86_64-unknown-linux-musl/lychee /usr/local/bin/lychee \
    && chmod +x /usr/local/bin/lychee \
    && rm -rf /tmp/lychee.tar.gz /tmp/lychee-x86_64-unknown-linux-musl

# ------------------------------------------------------------------------------
# Install python packages
# ------------------------------------------------------------------------------

ARG PIP_VER=26.1.2

COPY .devcontainer/requirements.txt /tmp/requirements.txt
COPY services/airlock-processor/requirements.txt /tmp/requirements-airlock-processor.txt
COPY services/airlock-processor/requirements-dev.txt /tmp/requirements-airlock-processor-dev.txt
COPY services/api/requirements.txt /tmp/requirements-api.txt
COPY services/api/requirements-dev.txt /tmp/requirements-api-dev.txt
COPY services/resource-processor/requirements.txt /tmp/requirements-resource-processor.txt
COPY services/resource-processor/requirements-dev.txt /tmp/requirements-resource-processor-dev.txt

RUN pip install --no-cache-dir --break-system-packages --upgrade "pip==${PIP_VER}"  \
    && pip install --no-cache-dir --break-system-packages \
        -r /tmp/requirements.txt \
        -r /tmp/requirements-airlock-processor.txt \
        -r /tmp/requirements-airlock-processor-dev.txt \
        -r /tmp/requirements-api.txt \
        -r /tmp/requirements-api-dev.txt \
        -r /tmp/requirements-resource-processor.txt \
        -r /tmp/requirements-resource-processor-dev.txt

# ------------------------------------------------------------------------------
# Install certbot
# ------------------------------------------------------------------------------

COPY .devcontainer/requirements-certbot.txt /tmp/requirements-certbot.txt

RUN python3 -m venv /opt/certbot-venv \
    && /opt/certbot-venv/bin/pip install --no-cache-dir --upgrade "pip==${PIP_VER}" \
    && /opt/certbot-venv/bin/pip install --no-cache-dir -r /tmp/requirements-certbot.txt \
    && ln -sf /opt/certbot-venv/bin/certbot /usr/local/bin/certbot

# ------------------------------------------------------------------------------
# Set working directory
# ------------------------------------------------------------------------------

WORKDIR /workspace
