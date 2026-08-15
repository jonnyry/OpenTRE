#!/bin/bash

function entra::get_script_dir() { cd "$(dirname "${BASH_SOURCE[0]}")" && pwd; }
source "$(entra::get_script_dir)/az.sh"

function entra::get_signed_in_user_id() {
  az::run --quiet ad signed-in-user show --query id --output tsv
}

function entra::get_signed_in_user_upn() {
  az::run --quiet ad signed-in-user show --query userPrincipalName --output tsv
}

function entra::get_user_id_by_upn() {
  local UPN="${1:?UPN not set}"

  local USER_ID
  USER_ID=$(az::run --quiet ad user list --upn "$UPN" --query "[].id" --output tsv --only-show-errors)

  if [[ -z "$USER_ID" ]]; then
    echo "Error: User not found: $UPN" >&2
    exit 1
  fi

  echo "$USER_ID"
}

function entra::is_user_in_security_group() {
  local USER_OBJECT_ID="${1:?USER_OBJECT_ID not set}"
  local GROUP_NAME="${2:?GROUP_NAME not set}"

  local GROUP_ID
  GROUP_ID=$(az::run --quiet ad group show --group "$GROUP_NAME" --query id -o tsv 2>/dev/null || true)

  if [[ -z "$GROUP_ID" ]]; then
    echo "Error: Security group not found: $GROUP_NAME" >&2
    exit 1
  fi

  local IS_MEMBER
  IS_MEMBER=$(az::run --quiet ad group member check --group "$GROUP_ID" --member-id "$USER_OBJECT_ID" --query value --output tsv)

 [[ "${IS_MEMBER,,}" == "true" ]]
}

function entra::add_user_to_security_group() {
  local USER_OBJECT_ID="${1:?USER_OBJECT_ID not set}"
  local GROUP_NAME="${2:?GROUP_NAME not set}"

  local GROUP_ID
  GROUP_ID=$(az::run --quiet ad group show --group "$GROUP_NAME" --query id -o tsv 2>/dev/null || true)

  if [[ -z "$GROUP_ID" ]]; then
    echo "Error: Security group not found: $GROUP_NAME" >&2
    exit 1
  fi

  az::run --quiet ad group member add --group "$GROUP_ID" --member-id "$USER_OBJECT_ID" --only-show-errors
}

function entra::get_msgraph_url() {
  echo "https://graph.microsoft.com/v1.0"
}

function entra::get_msgraph_appid() {
  echo "00000003-0000-0000-c000-000000000000"
}

function entra::get_msgraph_role() {
    local ROLE_NAME="${1:?ROLE_NAME not set}"

    local appRoleScope
    appRoleScope=$(entra::get_msgraph_role_id "${ROLE_NAME}")
    jq -c . <<- JSON
    {
        "id": "${appRoleScope}",
        "type": "Role"
    }
JSON
}

function entra::get_msgraph_role_id() {
    local ROLE_NAME="${1:?ROLE_NAME not set}"

    local msGraphAppId
    msGraphAppId=$(entra::get_msgraph_appid)
    local appRoleScope
    az ad sp show --id "${msGraphAppId}" --query "appRoles[?value=='${ROLE_NAME}'].id | [0]" --output tsv --only-show-errors
}

function entra::get_msgraph_sp() {
    local msGraphAppId
    msGraphAppId=$(entra::get_msgraph_appid)

    az ad sp list \
      --filter "appId eq '${msGraphAppId}'" \
      --query "[0].{id: id, appRoles: appRoles, oauth2PermissionScopes: oauth2PermissionScopes}" \
      --output json \
      --only-show-errors
}

function entra::get_msgraph_role_id_from_sp() {
    local sp="${1:?sp not set}"
    local roleName="${2:?roleName not set}"
    echo "${sp}" | jq -r --arg name "${roleName}" '.appRoles[] | select(.value==$name) | .id'
}

function entra::get_msgraph_scope_id_from_sp() {
    local sp="${1:?sp not set}"
    local scopeName="${2:?scopeName not set}"
    echo "${sp}" | jq -r --arg name "${scopeName}" '.oauth2PermissionScopes[] | select(.value==$name) | .id'
}

function entra::grant_admin_consent()
{
    local principalId="${1:?principalId not set}"
    local resourceId="${2:?resourceId not set}"
    local appRoleId="${3:?appRoleId not set}"
    local msGraphUri=""
    local is_enabled
    local data
    msGraphUri="$(entra::get_msgraph_url)"

    # test if enabled to avoid "Permission being assigned already exists on the object" error
    is_enabled=$(az rest --method GET \
      --uri "${msGraphUri}/servicePrincipals/${principalId}/appRoleAssignments" -o json \
      | jq -r ".value | map( select(.appRoleId==\"${appRoleId}\") ) | length")

    if [[ "$is_enabled" != "1" ]]; then
        data=$(jq -c . << JSON
        {
            "principalId": "${principalId}",
            "resourceId": "${resourceId}",
            "appRoleId": "${appRoleId}"
        }
JSON
    )
        az rest --method POST --uri "${msGraphUri}/servicePrincipals/${principalId}/appRoleAssignments" --body "${data}" --output none
    fi
}

function entra::is_user_assigned_app_role() {
    local userId="${1:?userId not set}"
    local resourceId="${2:?resourceId not set}"
    local appRoleId="${3:?appRoleId not set}"
    local msGraphUri=""
    local assignedCount
    msGraphUri="$(entra::get_msgraph_url)"

    assignedCount=$(az rest --method GET \
      --uri "${msGraphUri}/users/${userId}/appRoleAssignments" -o json \
      | jq -r --arg resourceId "${resourceId}" --arg appRoleId "${appRoleId}" \
        '.value | map( select(.resourceId==$resourceId and .appRoleId==$appRoleId) ) | length')

    [[ "$assignedCount" != "0" ]]
}

function entra::assign_app_role_to_user() {
    local userId="${1:?userId not set}"
    local resourceId="${2:?resourceId not set}"
    local appRoleId="${3:?appRoleId not set}"
    local msGraphUri=""
    local data

    entra::is_user_assigned_app_role "${userId}" "${resourceId}" "${appRoleId}" && return 0

    msGraphUri="$(entra::get_msgraph_url)"
    data=$(jq -c . << JSON
    {
        "principalId": "${userId}",
        "resourceId": "${resourceId}",
        "appRoleId": "${appRoleId}"
    }
JSON
    )
    az rest --method POST --uri "${msGraphUri}/users/${userId}/appRoleAssignments" --body "${data}" --output none
}

# Merges a new requiredResourceAccess entry for `resourceAppId` into an existing
# app's requiredResourceAccess array. Any prior entry for that resource is replaced
# (idempotent); entries for all other resources are preserved.
function entra::update_resource_access() {
    local existingObjectId="${1:?existingObjectId not set}"
    local resourceAppId="${2:?resourceAppId not set}"
    local requiredResourceAccessArray="${3:?requiredResourceAccessArray not set}"

    local msGraphUri
    msGraphUri="$(entra::get_msgraph_url)"

    # Fetch the app's current requiredResourceAccess, minus any existing entry for
    # this resourceAppId, so the merge below is idempotent.
    local existingResourceAccess
    existingResourceAccess=$(az rest --method GET \
      --uri "${msGraphUri}/applications/${existingObjectId}" \
      --headers Content-Type=application/json -o json \
      | jq -r --arg resourceAppId "${resourceAppId}" \
        'del(.requiredResourceAccess[] | select(.resourceAppId==$resourceAppId)) | .requiredResourceAccess')

    local requiredResourceAccess
    requiredResourceAccess=$(jq -n \
      --argjson new "${requiredResourceAccessArray}" \
      --argjson existing "${existingResourceAccess}" \
      '{requiredResourceAccess: ($new + $existing)}')

    az rest --method PATCH \
      --uri "${msGraphUri}/applications/${existingObjectId}" \
      --headers Content-Type=application/json \
      --body "${requiredResourceAccess}"
}


function entra::wait_for_new_app_registration() {
  local clientId="${1:?clientId not set}"

  local retries=10
  local counter=0
  local objectId

  objectId=$(az ad app list --filter "appId eq '${clientId}'" --query '[0].id' --output tsv --only-show-errors)

  while [[ -z $objectId && $counter -lt $retries ]]; do
      counter=$((counter+1))
      echo "Waiting for app registration with ID ${clientId} to show up (${counter}/${retries})..." >&2
      sleep 5
      objectId=$(az ad app list --filter "appId eq '${clientId}'" --query '[0].id' --output tsv --only-show-errors)
  done

  if [[ -z $objectId ]]; then
      echo "Failed" >&2
      exit 1
  fi

  echo "App registration \"${clientId}\" found." >&2
}

function entra::wait_for_new_service_principal() {
  local servicePrincipalId="${1:?servicePrincipalId not set}"

  local retries=10
  local counter=0
  local msGraphUri=""
  local output
  msGraphUri="$(entra::get_msgraph_url)"

  output=$(az rest --method GET --uri "${msGraphUri}/servicePrincipals/${servicePrincipalId}" 2>/dev/null || true)

  while [[ -z $output && $counter -lt $retries ]]; do
      counter=$((counter+1))
      echo "Waiting for service principal with ID ${servicePrincipalId} to show up (${counter}/${retries})..." >&2
      sleep 5
      output=$(az rest --method GET --uri "${msGraphUri}/servicePrincipals/${servicePrincipalId}" 2>/dev/null || true)
  done

  if [[ -z $output ]]; then
      echo "Failed" >&2
      exit 1
  fi

  echo "Service principal with ID ${servicePrincipalId} found" >&2
}

function entra::get_existing_app_by_name() {
  local appName="${1:?appName not set}"

  local existingApiApps
  local number_of_apps

  existingApiApps=$(az ad app list --display-name "$appName" -o json --only-show-errors)
  number_of_apps=$(echo "${existingApiApps}" | jq 'length')

  if [[ "${number_of_apps}" -gt 1 ]]; then
    echo "There are more than one applications with the name \"$appName\" already." >&2
    return 1
  fi

  if [[ "${number_of_apps}" -eq 1 ]]; then
    echo "${existingApiApps}" | jq -c '.[0]'
  fi

  return 0
}

function entra::get_service_principal_id_by_appid() {
  local APP_ID="${1:?APP_ID not set}"

  az::run --quiet ad sp list --filter "appId eq '${APP_ID}'" --query '[0].id' --output tsv --only-show-errors
}

function entra::get_app_role_id() {
  local APP_ID="${1:?APP_ID not set}"
  local ROLE_NAME="${2:?ROLE_NAME not set}"

  az::run --quiet ad app show --id "${APP_ID}" --query "appRoles[?value=='${ROLE_NAME}'].id | [0]" --output tsv --only-show-errors
}

function entra::get_existing_app_by_id() {
  local appId="${1:?appId not set}"

  local existingApiApps
  local number_of_apps

  existingApiApps=$(az ad app list --app-id "$appId" -o json --only-show-errors)
  number_of_apps=$(echo "${existingApiApps}" | jq 'length')

  if [[ "${number_of_apps}" -gt 1 ]]; then
    echo "There are more than one applications with the app ID \"$appId\" already." >&2
    return 1
  fi

  if [[ "${number_of_apps}" -eq 1 ]]; then
    echo "${existingApiApps}" | jq -c '.[0]'
  fi

  return 0
}


function entra::create_or_update_service_principal() {
  local applicationId="${1:?applicationId not set}"
  local autoResetPassword="${2:?autoResetPassword not set}"

  local spId
  spId=$(az ad sp list --filter "appId eq '${applicationId}'" --query '[0].id' --output tsv --only-show-errors)

  local resetPassword=0

  if [[ -z "$spId" ]]; then
      spId=$(az ad sp create --id "${applicationId}" --query 'id' --output tsv --only-show-errors)
      entra::wait_for_new_service_principal "${spId}"
      az ad app owner add --id "${applicationId}" --owner-object-id "${spId}" --only-show-errors
      resetPassword=1
  elif [[ "$autoResetPassword" == "true" ]]; then
      resetPassword=1
  fi

  local spPassword=""

  if [[ "$resetPassword" == 1 ]]; then
      spPassword=$(az ad sp credential reset --id "${spId}" --query 'password' --output tsv --only-show-errors)
  fi

  echo "${spPassword}"
}
