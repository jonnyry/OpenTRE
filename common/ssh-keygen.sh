#!/bin/bash

generate_ssh_keypair() {
    local -n pub_ref=$1
    local -n priv_ref=$2
    local key_file

    key_file="$(mktemp -u /tmp/opentre_ssh_XXXXXX)"
    ssh-keygen -t rsa -b 4096 -f "$key_file" -N "" -q

    # shellcheck disable=SC2034
    pub_ref="$(<"${key_file}.pub")"
    
    # shellcheck disable=SC2034
    priv_ref="$(<"$key_file")"

    rm -f "$key_file" "${key_file}.pub"
}