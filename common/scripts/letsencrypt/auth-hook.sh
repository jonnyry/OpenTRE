#!/bin/bash

WEB_STORAGE_ACCOUNT_NAME="${1:?WEB_STORAGE_ACCOUNT_NAME is required}"
WEB_STORAGE_CONTAINER_NAME="${2:?WEB_STORAGE_CONTAINER_NAME is required}"
TMP_DIR="${3:?TMP_DIR is required}"

echo "${CERTBOT_VALIDATION}" > "${TMP_DIR}/validation.txt"

az storage blob upload \
    --account-name "${WEB_STORAGE_ACCOUNT_NAME}" \
    --auth-mode login \
    --container-name "${WEB_STORAGE_CONTAINER_NAME}" \
    --file "${TMP_DIR}/validation.txt" \
    --name ".well-known/acme-challenge/${CERTBOT_TOKEN}" \
    --no-progress \
    --only-show-errors

sleep 10s
