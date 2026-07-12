#!/bin/bash
set -o errexit
set -o pipefail
set -o nounset
shopt -s inherit_errexit

# ---------------------------------------------------------------------------
# clear-github-workflow-runs.sh
#
# Clears GitHub Actions workflow runs and/or deployments for a given repo.
# Queries the count of each first and prompts for confirmation before deleting,
# so you always know exactly what you're about to remove.
#
# Requirements: gh CLI — install with: apt install gh
#
# Usage: ./clear-github.sh org-name/repo-name
# ---------------------------------------------------------------------------

if ! command -v gh &> /dev/null; then
    echo "gh cli is not installed. Please install with: apt install gh"
    exit 1
fi

if [ -z "${1:-}" ]; then
    echo "Usage: $0 org-name/repo-name"
    exit 1
fi

repo=$1

if [[ "$repo" != */* ]]; then
    echo "Error: repo must be in the format org-name/repo-name (got: \"$repo\")"
    exit 1
fi

echo ""
echo "Querying GitHub for repo: $repo"
echo ""

echo "Fetching workflow runs..."
if ! raw_runs=$(gh run list --repo "$repo" --limit 100 --json databaseId 2>/dev/null); then
    echo "Error: repository \"$repo\" not found or you don't have access."
    exit 1
fi
workflow_runs=$(echo "$raw_runs" | jq '.[].databaseId')
if [ -z "$workflow_runs" ]; then
    run_count=0
else
    run_count=$(echo "$workflow_runs" | wc -l | tr -d ' ')
fi

echo "Fetching deployments..."
if ! raw_deployments=$(gh api --method GET "https://api.github.com/repos/${repo}/deployments?per_page=100" 2>/dev/null); then
    echo "Error: repository \"$repo\" not found or you don't have access."
    exit 1
fi
deployments=$(echo "$raw_deployments" | jq '.[].id')
if [ -z "$deployments" ]; then
    deployment_count=0
else
    deployment_count=$(echo "$deployments" | wc -l | tr -d ' ')
fi

echo ""
echo "  Workflow runs : $run_count"
echo "  Deployments   : $deployment_count"
echo ""

if [ "$run_count" -eq 0 ] && [ "$deployment_count" -eq 0 ]; then
    echo "Nothing to delete. Exiting."
    exit 0
fi

echo "What would you like to delete?"
[ "$run_count"       -gt 0 ] && echo "  1) Workflow runs ($run_count)"       || echo "  1) Workflow runs (none)"
[ "$deployment_count" -gt 0 ] && echo "  2) Deployments ($deployment_count)" || echo "  2) Deployments (none)"
echo "  3) Both"
echo "  4) Cancel"
echo ""
read -rp "Enter choice [1-4]: " choice

delete_runs() {
    if [ "$run_count" -eq 0 ]; then
        echo "No workflow runs to delete."
        return
    fi
    echo "Deleting $run_count workflow run(s)..."
    for runId in $workflow_runs; do
        gh run delete "$runId" --repo "$repo" || true
    done
}

delete_deployments() {
    if [ "$deployment_count" -eq 0 ]; then
        echo "No deployments to delete."
        return
    fi
    echo "Deleting $deployment_count deployment(s)..."
    for deploymentId in $deployments; do
        echo "  Deleting deployment $deploymentId"
        gh api --method DELETE "https://api.github.com/repos/${repo}/deployments/${deploymentId}" || true
    done
}

echo ""
case $choice in
    1) delete_runs ;;
    2) delete_deployments ;;
    3) delete_runs; delete_deployments ;;
    *) echo "Cancelled."; exit 0 ;;
esac

echo ""
echo "Finished."
