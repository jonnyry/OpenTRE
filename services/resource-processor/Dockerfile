FROM python:3.12-slim-bookworm

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# ------------------------------------------------------------------------------
# Install pre-req packages
# ------------------------------------------------------------------------------

# hadolint ignore=DL3008
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        gnupg \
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

# Docker CLI
RUN mkdir -p /etc/apt/keyrings \
    && curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor -o /etc/apt/keyrings/docker.gpg \
    && chmod a+r /etc/apt/keyrings/docker.gpg \
    && printf "Types: deb\nURIs: https://download.docker.com/linux/debian\nSuites: %s\nComponents: stable\nArchitectures: %s\nSigned-by: /etc/apt/keyrings/docker.gpg\n" "${DOCKER_REPO}" "$(dpkg --print-architecture)" \
        | tee /etc/apt/sources.list.d/docker.sources

# ------------------------------------------------------------------------------
# Install APT packages
# ------------------------------------------------------------------------------

ARG AZ_VER=2.87.0
ARG DOCKER_CE_CLI_VER="5:29.6.1-1~debian.12~bookworm"

RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        azure-cli=${AZ_VER}-1~${AZ_REPO} \
        docker-ce-cli=${DOCKER_CE_CLI_VER} \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# ------------------------------------------------------------------------------
# Install python packages
# ------------------------------------------------------------------------------

COPY ./requirements.txt /tmp/

RUN python3 -m pip install --break-system-packages --no-cache-dir "pip==26.1.2" \
    && python3 -m pip install --no-cache-dir --break-system-packages -r /tmp/requirements.txt

ENV PYTHONPATH=.

# ------------------------------------------------------------------------------
# Copy app
# ------------------------------------------------------------------------------

COPY . /app

RUN chmod +x /app/run.sh

WORKDIR /app/

# ------------------------------------------------------------------------------
# Set startup
# ------------------------------------------------------------------------------

EXPOSE 8080

CMD ["./run.sh"]
