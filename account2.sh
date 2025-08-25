#!/bin/bash

# GitHub API details
GITHUB_API_URL="https://api.github.com"
GITHUB_OWNER="optum-labs"         # Replace with your GitHub organization name
GITHUB_TOKEN="your_personal_access_token"  # Your GitHub Personal Access Token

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

# Function to fetch all repositories with pagination
fetch_all_repos() {
    local page=1
    local per_page=100
    local all_repos=""
    
    while true; do
        echo "Fetching repositories page $page..." >&2
        
        local response=$(curl -s -H "Authorization: token $GITHUB_TOKEN" \
            "$GITHUB_API_URL/orgs/$GITHUB_OWNER/repos?per_page=$per_page&page=$page&type=all")
        
        # Check if the response contains an error
        if echo "$response" | jq -e '.message' > /dev/null 2>&1; then
            echo "Error fetching repositories: $(echo "$response" | jq -r '.message')" >&2
            exit 1
        fi
        
        local repos_on_page=$(echo "$response" | jq -r '.[].name' 2>/dev/null)
        
        # If no repositories on this page, we're done
        if [[ -z "$repos_on_page" ]]; then
            break
        fi
        
        all_repos="$all_repos$repos_on_page"$'\n'
        page=$((page + 1))
    done
    
    echo "$all_repos"
}

# Fetch all repositories in the organization
echo "Fetching all repositories from organization: $GITHUB_OWNER"
repos=$(fetch_all_repos | grep -v '^$')

if [[ -z "$repos" ]]; then
    echo "No repositories found or error occurred."
    exit 1
fi

repo_count=$(echo "$repos" | wc -l)
echo "Found $repo_count repositories to check."
echo "----------------------------------------"

# Loop through all repositories
current_repo=0
while IFS= read -r repo; do
    if [[ -n "$repo" ]]; then
        current_repo=$((current_repo + 1))
        echo "[$current_repo/$repo_count] Checking repository: $repo"
        
        # Fetch repository variables using GitHub API
        response=$(curl -s -H "Authorization: token $GITHUB_TOKEN" \
            "$GITHUB_API_URL/repos/$GITHUB_OWNER/$repo/actions/variables")
        
        # Check if the API call was successful
        if echo "$response" | jq -e '.message' > /dev/null 2>&1; then
            echo "  Warning: Could not fetch variables for '$repo': $(echo "$response" | jq -r '.message')"
            echo "  ----------------------------------------"
            continue
        fi
        
        # Loop through accounts and check if they are in the repository variables
        found_any=false
        for account in "${accounts[@]}"; do
            if echo "$response" | jq -r '.variables[].value' 2>/dev/null | grep -q "$account"; then
                echo "  ✓ Account '$account' is referenced in repository variables"
                found_any=true
            fi
        done
        
        if [[ "$found_any" == false ]]; then
            echo "  ✗ None of the specified accounts found in repository variables"
        fi
        
        echo "  ----------------------------------------"
    fi
done <<< "$repos"

echo "Repository variable check completed."