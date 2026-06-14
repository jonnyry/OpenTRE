FROM mcr.microsoft.com/vscode/devcontainers/python:dev-3.14-trixie

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# ---------------------------------------
# Install pre-req packages
# ---------------------------------------

# hadolint ignore=DL3008
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        apt-transport-https \
        ca-certificates \ 
        curl gnupg \
        lsb-release \
        wget \
        shellcheck \
        dnsutils \
    && rm -rf /var/lib/apt/lists/*

# ---------------------------------------
# Install Azure CLI
# ---------------------------------------

ARG AZ_VER=2.87.0
ARG AZ_REPO=bookworm

# hadolint ignore=DL4006
RUN mkdir -p /etc/apt/keyrings \
    && curl -sLS https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor | tee /etc/apt/keyrings/microsoft.gpg > /dev/null \
    && chmod go+r /etc/apt/keyrings/microsoft.gpg \
    && printf "Types: deb\nURIs: https://packages.microsoft.com/repos/azure-cli/\nSuites: %s\nComponents: main\nArchitectures: %s\nSigned-by: /etc/apt/keyrings/microsoft.gpg\n" "${AZ_REPO}" "$(dpkg --print-architecture)" | tee /etc/apt/sources.list.d/azure-cli.sources \    && apt-get update \
    && apt-get install -y --no-install-recommends \
        azure-cli=${AZ_VER}-1~${AZ_REPO} \
    && rm -rf /var/lib/apt/lists/*

# ---------------------------------------
# Install GitHub CLI
# ---------------------------------------

ARG GH_VER=2.94.0

RUN mkdir -p /etc/apt/keyrings \
    && curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | tee /etc/apt/keyrings/githubcli-archive-keyring.gpg > /dev/null \
    && chmod go+r /etc/apt/keyrings/githubcli-archive-keyring.gpg \
    && echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | tee /etc/apt/sources.list.d/github-cli.list > /dev/null \
    && apt-get update \
    && apt-get install -y --no-install-recommends \ 
        gh=${GH_VER} \
    && rm -rf /var/lib/apt/lists/*

# ---------------------------------------
# Install Bicep CLI
# ---------------------------------------

ARG BICEP_VER=v0.44.1

USER vscode
RUN az bicep install --version ${BICEP_VER}

USER root

# ---------------------------------------
# Install actionlint
# ---------------------------------------

ARG ACTIONLINT_VER=1.7.7

RUN curl -sL "https://github.com/rhysd/actionlint/releases/download/v${ACTIONLINT_VER}/actionlint_${ACTIONLINT_VER}_linux_amd64.tar.gz" \
    | tar -xz -C /usr/local/bin actionlint

# ---------------------------------------
# Install hadolint
# ---------------------------------------

ARG HADOLINT_VER=2.12.0

RUN curl -sL "https://github.com/hadolint/hadolint/releases/download/v${HADOLINT_VER}/hadolint-Linux-x86_64" \
    -o /usr/local/bin/hadolint \
    && chmod +x /usr/local/bin/hadolint

# ---------------------------------------
# Install Python packages
# ---------------------------------------
COPY requirements.txt /tmp/requirements.txt

RUN python -m pip install --no-cache-dir "pip==26.1.2" \
    && python -m pip install --no-cache-dir -r /tmp/requirements.txt


# ---------------------------------------
# Set working directory
# ---------------------------------------

USER vscode
WORKDIR /workspace
