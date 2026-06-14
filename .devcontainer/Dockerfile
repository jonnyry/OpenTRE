FROM mcr.microsoft.com/vscode/devcontainers/python:dev-3.14-trixie

# ---------------------------------------
# Install pre-req packages
# ---------------------------------------

RUN apt-get update \ 
    && apt-get install -y \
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

RUN mkdir -p /etc/apt/keyrings \
    && curl -sLS https://packages.microsoft.com/keys/microsoft.asc | gpg --dearmor | tee /etc/apt/keyrings/microsoft.gpg > /dev/null \
    && chmod go+r /etc/apt/keyrings/microsoft.gpg \
    && echo "Types: deb\nURIs: https://packages.microsoft.com/repos/azure-cli/\nSuites: ${AZ_REPO}\nComponents: main\nArchitectures: $(dpkg --print-architecture)\nSigned-by: /etc/apt/keyrings/microsoft.gpg" | tee /etc/apt/sources.list.d/azure-cli.sources \
    && apt-get update \
    && apt-get install -y \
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
    && apt-get install -y \ 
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
# Install Python packages
# ---------------------------------------
COPY requirements.txt /tmp/requirements.txt

RUN python -m pip install --upgrade pip
RUN python -m pip install --no-cache-dir -r /tmp/requirements.txt


# ---------------------------------------
# Set working directory
# ---------------------------------------

WORKDIR /workspace
