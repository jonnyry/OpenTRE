#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ------------------------------------------------------------------
# Deregisters all Azure resource providers EXCEPT the ones that are
# registered by default on a brand-new subscription.
#
# Used for testing the resource provider registration in tofu
#
# Usage:
#   ./deregister-providers.sh          # dry run
#   ./deregister-providers.sh --apply  # actually unregisters
#
# Safety:
#   - Defaults to dry-run. You must pass --apply to make changes.
#   - Warns (and skips by default) if existing resources depend on a
#     provider you're about to unregister. Use --force to override.
#
# "Default" providers are derived dynamically where the registrationPolicy
# field equals "RegistrationFree" - these are treated as the baseline defaults
# ------------------------------------------------------------------

function main() {
  local apply=false
  local force=false
  local arg

  for arg in "$@"; do
    case "$arg" in
      --apply) apply=true ;;
      --force) force=true ;;
      *)
        echo "Unknown argument: $arg"
        echo "Usage: $0 [--apply] [--force]"
        exit 1
        ;;
    esac
  done

  echo -e "\e[34m»»» 🔍 Fetching currently registered providers and their registration policy...\e[0m"

  # Providers that are Registered AND require explicit registration
  # (i.e. NOT RegistrationFree) — these are the deregistration candidates.
  local to_remove
  mapfile -t to_remove < <(az provider list \
    --query "[?registrationState=='Registered' && registrationPolicy!='RegistrationFree'].namespace" \
    --output tsv | sort)

  # Just for the summary output below
  local default_count
  default_count=$(az provider list \
    --query "length([?registrationState=='Registered' && registrationPolicy=='RegistrationFree'])" \
    --output tsv)

  echo -e "\e[34m»»» Found ${default_count} RegistrationFree (default) providers — leaving these alone.\e[0m"
  echo

  if [[ ${#to_remove[@]} -eq 0 ]]; then
    echo -e "\e[32m»»» ✅ Nothing to do — only default providers are registered.\e[0m"
    return 0
  fi

  echo -e "\e[33m»»» The following ${#to_remove[@]} non-default providers were found:\e[0m"
  printf '  - %s\n' "${to_remove[@]}"
  echo

  if [[ "$apply" == false ]]; then
    echo -e "\e[36m»»» Dry run only — no changes made. Re-run with --apply to unregister these.\e[0m"
    return 0
  fi

  local ns resource_count
  for ns in "${to_remove[@]}"; do
    echo -e "\e[34m»»» Checking for existing resources under ${ns}...\e[0m"
    resource_count=$(az resource list --query "length([?starts_with(type, '${ns}/')])" --output tsv 2>/dev/null || echo "0")

    if [[ "$resource_count" != "0" ]] && [[ "$force" == false ]]; then
      echo -e "\e[31m»»»   ⚠️ Skipping ${ns} — ${resource_count} existing resource(s) depend on it. Use --force to override (not recommended).\e[0m"
      continue
    fi

    if [[ "$resource_count" != "0" ]] && [[ "$force" == true ]]; then
      echo -e "\e[31m»»»   ⚠️ ${ns} has ${resource_count} existing resource(s) but --force was set — proceeding anyway.\e[0m"
    fi

    echo -e "\e[34m»»»   Unregistering ${ns}...\e[0m"
    az provider unregister --namespace "$ns" > /dev/null
    echo -e "\e[34m»»»   ${ns} unregistration submitted.\e[0m"
  done

  echo
  echo -e "\e[32m»»» ✅ Done. Note: unregistration is asynchronous — check status with:\e[0m"
  echo "     az provider list --query \"[?registrationState=='Unregistering']\" --output table"
}

main "$@"
