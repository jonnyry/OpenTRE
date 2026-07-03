#!/bin/bash

function ssh-keygen::generate_keypair() {
    local -n PUB_REF=$1
    local -n PRIV_REF=$2
    local KEY_FILE

    KEY_FILE="$(mktemp -u /tmp/opentre_ssh_XXXXXX)"
    ssh-keygen -t rsa -b 4096 -f "$KEY_FILE" -N "" -q

    # shellcheck disable=SC2034
    PUB_REF="$(<"${KEY_FILE}.pub")"

    # shellcheck disable=SC2034
    PRIV_REF="$(<"$KEY_FILE")"

    rm -f "$KEY_FILE" "${KEY_FILE}.pub"
}
