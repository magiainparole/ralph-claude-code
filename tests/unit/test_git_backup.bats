#!/usr/bin/env bats
# Unit tests for git backup & rollback feature (Issue #23)

load '../helpers/test_helper'

setup() {
    TEST_DIR="$(mktemp -d)"
    cd "$TEST_DIR"

    # Initialize git repo for backup tests
    git init > /dev/null 2>&1
    git config user.email "test@example.com"
    git config user.name "Test User"
    git config core.autocrlf false

    # Create initial commit
    echo "initial" > file.txt
    git add file.txt
    git commit -m "initial commit" > /dev/null 2>&1

    export RALPH_DIR=".ralph"
    export GIT_BACKUP_ENABLED=true
    export GIT_BACKUP_MAX_TAGS=20
    mkdir -p "$RALPH_DIR"

    source "${BATS_TEST_DIRNAME}/../../lib/git_backup.sh"
}

teardown() {
    if [[ -n "$TEST_DIR" && -d "$TEST_DIR" ]]; then
        rm -rf "$TEST_DIR"
    fi
}

# ==========================================================================
# create_backup tests
# ==========================================================================

@test "create_backup creates a tag" {
    run create_backup 1
    assert_success
    [[ "$output" == ralph-backup/* ]]
}

@test "create_backup tag contains loop number" {
    run create_backup 5
    assert_success
    [[ "$output" == *"loop-5"* ]]
}

@test "create_backup does nothing when disabled" {
    GIT_BACKUP_ENABLED=false
    run create_backup 1
    assert_success
    assert_output ""
}

@test "create_backup creates unique tags per loop" {
    run create_backup 1
    local tag1="$output"
    sleep 1  # Ensure different timestamp
    run create_backup 2
    local tag2="$output"
    [[ "$tag1" != "$tag2" ]]
}

# ==========================================================================
# list_backups tests
# ==========================================================================

@test "list_backups shows created backups" {
    create_backup 1
    create_backup 2

    run list_backups
    assert_success
    [[ $(echo "$output" | wc -l) -ge 2 ]]
}

@test "list_backups returns empty for no backups" {
    run list_backups
    assert_success
    [[ -z "$output" ]]
}

# ==========================================================================
# get_latest_backup tests
# ==========================================================================

@test "get_latest_backup returns a valid backup tag" {
    create_backup 1 >/dev/null 2>&1
    create_backup 2 >/dev/null 2>&1

    run get_latest_backup
    assert_success
    # Should return a ralph-backup tag
    [[ "$output" == ralph-backup/* ]]
}

# ==========================================================================
# rollback_to_backup tests
# ==========================================================================

@test "rollback_to_backup resets to tag" {
    create_backup 1

    # Make changes after backup
    echo "new content" > file.txt
    git add file.txt
    git commit -m "change after backup" > /dev/null 2>&1

    local tag=$(get_latest_backup)
    run rollback_to_backup "$tag"
    assert_success
}

@test "rollback_to_backup fails with invalid tag" {
    run rollback_to_backup "nonexistent-tag"
    assert_failure
}

@test "rollback_to_backup fails with empty tag" {
    run rollback_to_backup ""
    assert_failure
}

# ==========================================================================
# cleanup_old_backups tests
# ==========================================================================

@test "cleanup_old_backups removes excess tags" {
    # Create 5 backups
    for i in 1 2 3 4 5; do
        create_backup $i >/dev/null 2>&1
        sleep 1
    done

    # Keep only 2
    run cleanup_old_backups 2
    assert_success

    # Should have deleted 3
    [[ "$output" -eq 3 ]]

    # Should have 2 remaining
    local remaining=$(list_backups | wc -l)
    [[ "$remaining" -eq 2 ]]
}

@test "cleanup_old_backups does nothing under limit" {
    create_backup 1
    create_backup 2

    run cleanup_old_backups 10
    assert_success
    [[ "$output" -eq 0 ]]
}

# ==========================================================================
# CLI integration tests
# ==========================================================================

@test "--list-backups flag exists in help text" {
    local script="${BATS_TEST_DIRNAME}/../../ralph_loop.sh"
    run grep '\-\-list-backups' "$script"
    assert_success
}

@test "--rollback flag exists in help text" {
    local script="${BATS_TEST_DIRNAME}/../../ralph_loop.sh"
    run grep '\-\-rollback' "$script"
    assert_success
}

@test "git_backup.sh is sourced in ralph_loop.sh" {
    local script="${BATS_TEST_DIRNAME}/../../ralph_loop.sh"
    run grep 'source.*git_backup.sh' "$script"
    assert_success
}
