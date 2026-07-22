ARG BASE_IMAGE
ARG BASE_IMAGE_VER

FROM ${BASE_IMAGE}:${BASE_IMAGE_VER}

# ------------------------------------------------------------------------------
# Install python
# ------------------------------------------------------------------------------

# hadolint ignore=DL3008
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        libaugeas0 \
        python3 \
        python3-pip \
        python3.11-venv \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# ------------------------------------------------------------------------------
# Install certbot
# ------------------------------------------------------------------------------

ARG CERTBOT_VER=5.7.0
ARG PIP_VER=26.1.2

RUN python3 -m venv /opt/certbot-venv \
    && /opt/certbot-venv/bin/pip install --no-cache-dir --upgrade "pip==${PIP_VER}" \
    && /opt/certbot-venv/bin/pip install --no-cache-dir "certbot==${CERTBOT_VER}" \
    && ln -sf /opt/certbot-venv/bin/certbot /usr/local/bin/certbot

# ------------------------------------------------------------------------------
# Copy template files
# ------------------------------------------------------------------------------

COPY / /template/
