#!/bin/bash

# GitHub API details
GITHUB_API_URL="https://api.github.com"
GITHUB_OWNER="Samuelshorun"         # Replace with your GitHub organization name
GITHUB_TOKEN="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"  # Your GitHub Personal Access Token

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

# Function to search for account in repository content using GitHub Search API
# Only searches in relevant file types where service accounts would be used
search_in_repo_content() {
    local repo="$1"
    local account="$2"
    
    # Define file extensions and names where service accounts are typically used
    local file_patterns=(
        "extension:yml"
        "extension:yaml" 
        "extension:json"
        "extension:py"
        "extension:sh"
        "extension:bash"
        "extension:js"
        "extension:ts"
        "extension:java"
        "extension:scala"
        "extension:go"
        "extension:tf"        # Terraform
        "extension:tfvars"    # Terraform variables
        "extension:properties"
        "extension:conf"
        "extension:config"
        "extension:ini"
        "extension:env"
        "filename:.env"
        "filename:Dockerfile"
        "filename:docker-compose.yml"
        "filename:docker-compose.yaml"
        "filename:Jenkinsfile"
        "filename:pom.xml"
        "filename:build.gradle"
        "filename:requirements.txt"
        "filename:package.json"
        "filename:setup.py"
    )
    
    # Search through each relevant file pattern
    for pattern in "${file_patterns[@]}"; do
        local search_response=$(curl -s -H "Authorization: token $GITHUB_TOKEN" \
            "$GITHUB_API_URL/search/code?q=$account+repo:$GITHUB_OWNER/$repo+$pattern")
        
        # Check if search was successful and has results
        if echo "$search_response" | jq -e '.total_count' > /dev/null 2>&1; then
            local total_count=$(echo "$search_response" | jq -r '.total_count')
            if [[ "$total_count" -gt 0 ]]; then
                return 0  # Found
            fi
        fi
        
        # Small delay to avoid rate limiting
        sleep 0.05
    done
    
    return 1  # Not found
}

# Function to check repository variables
check_repo_variables() {
    local repo="$1"
    local found_accounts=()
    
    # Fetch repository variables using GitHub API
    local response=$(curl -s -H "Authorization: token $GITHUB_TOKEN" \
        "$GITHUB_API_URL/repos/$GITHUB_OWNER/$repo/actions/variables")
    
    # Check if the API call was successful
    if echo "$response" | jq -e '.message' > /dev/null 2>&1; then
        echo "  Warning: Could not fetch variables for '$repo': $(echo "$response" | jq -r '.message')"
        return 1
    fi
    
    # Loop through accounts and check if they are in the repository variables
    for account in "${accounts[@]}"; do
        if echo "$response" | jq -r '.variables[].value' 2>/dev/null | grep -q "$account"; then
            found_accounts+=("$account")
        fi
    done
    
    if [[ ${#found_accounts[@]} -gt 0 ]]; then
        printf "  ✓ Found in variables: %s\n" "$(IFS=', '; echo "${found_accounts[*]}")"
        return 0
    fi
    
    return 1
}

# Function to check repository content
check_repo_content() {
    local repo="$1"
    local found_accounts=()
    
    # Loop through accounts and search in repository content
    for account in "${accounts[@]}"; do
        if search_in_repo_content "$repo" "$account"; then
            found_accounts+=("$account")
        fi
        # Add a small delay to avoid hitting rate limits
        sleep 0.1
    done
    
    if [[ ${#found_accounts[@]} -gt 0 ]]; then
        printf "  ✓ Found in content: %s\n" "$(IFS=', '; echo "${found_accounts[*]}")"
        return 0
    fi
    
    return 1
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
echo "Note: This script checks repository variables AND operational code/config files."
echo "Excludes documentation files (README, .md, .txt, etc.) to focus on actual usage."
echo "Content search may take longer due to API rate limits."
echo "=========================================="

# Create summary variables
total_repos_with_accounts=0
repos_with_variables=0
repos_with_content=0
declare -A account_summary

# Initialize account summary
for account in "${accounts[@]}"; do
    account_summary["$account"]=0
done

# Loop through all repositories
current_repo=0
while IFS= read -r repo; do
    if [[ -n "$repo" ]]; then
        current_repo=$((current_repo + 1))
        echo "[$current_repo/$repo_count] Checking repository: $repo"
        
        found_in_variables=false
        found_in_content=false
        
        # Check repository variables
        if check_repo_variables "$repo"; then
            found_in_variables=true
            repos_with_variables=$((repos_with_variables + 1))
        fi
        
        # Check repository content
        if check_repo_content "$repo"; then
            found_in_content=true
            repos_with_content=$((repos_with_content + 1))
        fi
        
        # Update totals
        if [[ "$found_in_variables" == true || "$found_in_content" == true ]]; then
            total_repos_with_accounts=$((total_repos_with_accounts + 1))
            echo "  📋 Summary: Found accounts in this repository"
        else
            echo "  ✗ No specified accounts found in variables or content"
        fi
        
        echo "  ----------------------------------------"
        
        # Add a small delay between repositories to be respectful of API limits
        sleep 0.2
    fi
done <<< "$repos"

echo "=========================================="
echo "FINAL SUMMARY:"
echo "Total repositories checked: $repo_count"
echo "Repositories with accounts in variables: $repos_with_variables"
echo "Repositories with accounts in content: $repos_with_content"
echo "Total repositories with any account references: $total_repos_with_accounts"
echo "=========================================="
echo "Repository check completed."