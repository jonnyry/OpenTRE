#!/bin/bash
set -e

SOCK_GID=$(stat -c '%g' /var/run/docker.sock)

if [ "$SOCK_GID" = "0" ]; then
    # Docker Desktop (Windows/Mac) exposes the socket owned by root with no
    # real docker group. Opening permissions to all is safe here since we're
    # already inside Docker Desktop's VM.
    sudo chmod 666 /var/run/docker.sock
else
    # Linux - match the docker group GID to the socket's GID so the
    # vscode user can access it without opening broad permissions.
    if getent group docker > /dev/null 2>&1; then
        sudo groupmod -g "$SOCK_GID" docker
    else
        sudo groupadd -g "$SOCK_GID" docker
    fi
    sudo usermod -aG docker vscode
fi