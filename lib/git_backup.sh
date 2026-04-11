#!/bin/bash
# Git Backup & Rollback Component for Ralph (Issue #23)
# Creates lightweight git tags before each loop for easy rollback

# Configuration
GIT_BACKUP_ENABLED="${GIT_BACKUP_ENABLED:-true}"
GIT_BACKUP_MAX_TAGS="${GIT_BACKUP_MAX_TAGS:-20}"  # Keep last N backup tags

# Tag prefix for Ralph backups
RALPH_TAG_PREFIX="ralph-backup"

# Create a backup tag before loop execution
# Usage: create_backup <loop_number>
# Returns: tag name on success, empty on failure
create_backup() {
    local loop_number=${1:-0}

    if [[ "$GIT_BACKUP_ENABLED" != "true" ]]; then
        return 0
    fi

    # Verify we're in a git repo
    if ! command -v git &>/dev/null || ! git rev-parse --git-dir &>/dev/null 2>&1; then
        return 0
    fi

    local current_sha
    current_sha=$(git rev-parse --short HEAD 2>/dev/null || echo "")
    if [[ -z "$current_sha" ]]; then
        return 0
    fi

    local timestamp
    timestamp=$(date '+%Y%m%d-%H%M%S' 2>/dev/null || echo "unknown")
    local tag_name="${RALPH_TAG_PREFIX}/loop-${loop_number}-${timestamp}"

    # Create lightweight tag (no annotation to keep it fast)
    if git tag "$tag_name" 2>/dev/null; then
        echo "$tag_name"
        return 0
    fi

    return 1
}

# Rollback to a specific backup tag
# Usage: rollback_to_backup <tag_name>
rollback_to_backup() {
    local tag_name=$1

    if [[ -z "$tag_name" ]]; then
        echo "ERROR: No tag name provided" >&2
        return 1
    fi

    # Verify tag exists
    if ! git rev-parse "$tag_name" &>/dev/null 2>&1; then
        echo "ERROR: Tag '$tag_name' not found" >&2
        return 1
    fi

    # Reset to the tag (keeps changes in working directory)
    git reset "$tag_name" 2>/dev/null
    return $?
}

# List all Ralph backup tags (most recent first)
list_backups() {
    if ! command -v git &>/dev/null || ! git rev-parse --git-dir &>/dev/null 2>&1; then
        return 0
    fi

    git tag -l "${RALPH_TAG_PREFIX}/*" --sort=-creatordate 2>/dev/null
}

# Get the most recent backup tag
get_latest_backup() {
    list_backups | head -1
}

# Clean up old backup tags, keeping only the most recent N
cleanup_old_backups() {
    local max_tags=${1:-$GIT_BACKUP_MAX_TAGS}

    if ! command -v git &>/dev/null || ! git rev-parse --git-dir &>/dev/null 2>&1; then
        return 0
    fi

    local tags
    tags=$(list_backups)
    local count=0
    local deleted=0

    while IFS= read -r tag; do
        [[ -z "$tag" ]] && continue
        count=$((count + 1))
        if [[ $count -gt $max_tags ]]; then
            git tag -d "$tag" >/dev/null 2>&1
            deleted=$((deleted + 1))
        fi
    done <<< "$tags"

    echo "$deleted"
}
