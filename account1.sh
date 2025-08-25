#!/bin/bash

# GitHub API details
GITHUB_API_URL="https://api.github.com"
GITHUB_OWNER="optum-labs"         # Replace with your GitHub organization name
GITHUB_TOKEN="your_personal_access_token"  # Your GitHub Personal Access Token

# Team Slug (use the slug for the "best" team)
TEAM_SLUG="UAIS_GHEC_Security"

# List of accounts to check
accounts=(
    "sid_idap_oea"
    "wbench_sa_test"
    "oea_usr_ingest"
    "runx_kbm_data"
    "oiqs_data_trans"
    "secapit_101694"
    "sid_jenkins_oea"
)

# Fetch all repositories associated with the 'best' team
repos=$(curl -s -H "Authorization: token $GITHUB_TOKEN" "$GITHUB_API_URL/orgs/$GITHUB_OWNER/teams/$TEAM_SLUG/repos?per_page=100" | jq -r '.[].name')

# Loop through repositories
for repo in $repos; do
    echo "Checking repository: $repo"
    
    # Fetch repository variables using GitHub API
    response=$(curl -s -H "Authorization: token $GITHUB_TOKEN" "$GITHUB_API_URL/repos/$GITHUB_OWNER/$repo/actions/variables")

    # Loop through accounts and check if they are in the repository variables
    for account in "${accounts[@]}"; do
        if echo "$response" | grep -q "\"value\":.*$account"; then
            echo "Account '$account' is referenced in the repository variables of '$repo'."
        else
            echo "Account '$account' is NOT referenced in the repository variables of '$repo'."
        fi
    done
done
