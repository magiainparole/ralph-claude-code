#!/usr/bin/env bats
# Unit tests for desktop notifications feature (Issue #22)

load '../helpers/test_helper'

setup() {
    TEST_DIR="$(mktemp -d)"
    cd "$TEST_DIR"

    export RALPH_DIR=".ralph"
    mkdir -p "$RALPH_DIR"

    source "${BATS_TEST_DIRNAME}/../../lib/notifications.sh"
}

teardown() {
    if [[ -n "$TEST_DIR" && -d "$TEST_DIR" ]]; then
        rm -rf "$TEST_DIR"
    fi
}

# ==========================================================================
# detect_notify_cmd tests
# ==========================================================================

@test "detect_notify_cmd returns 'none' when notifications disabled" {
    NOTIFICATIONS_ENABLED=false
    run detect_notify_cmd
    assert_success
    assert_output "none"
}

@test "detect_notify_cmd returns a valid command on this platform" {
    NOTIFICATIONS_ENABLED=true
    run detect_notify_cmd
    assert_success
    # Should be one of: notify-send, osascript, powershell, none
    [[ "$output" =~ ^(notify-send|osascript|powershell|none)$ ]]
}

# ==========================================================================
# send_notification tests
# ==========================================================================

@test "send_notification succeeds silently when disabled" {
    NOTIFICATIONS_ENABLED=false
    run send_notification "Test" "Hello" "normal"
    assert_success
}

@test "send_notification does not crash with any urgency level" {
    # Even if notification system not available, should not error
    run send_notification "Test Title" "Test Message" "low"
    assert_success
    run send_notification "Test Title" "Test Message" "normal"
    assert_success
    run send_notification "Test Title" "Test Message" "critical"
    assert_success
}

# ==========================================================================
# Helper function tests
# ==========================================================================

@test "notify_loop_complete does not crash" {
    run notify_loop_complete 5 "project_complete"
    assert_success
}

@test "notify_circuit_breaker does not crash" {
    run notify_circuit_breaker "OPEN"
    assert_success
}

@test "notify_error does not crash" {
    run notify_error "Something went wrong"
    assert_success
}

@test "notify_api_limit does not crash" {
    run notify_api_limit
    assert_success
}

@test "notify_permission_denied does not crash" {
    run notify_permission_denied "npm install"
    assert_success
}

# ==========================================================================
# Integration tests
# ==========================================================================

@test "notifications.sh is sourced in ralph_loop.sh" {
    local script="${BATS_TEST_DIRNAME}/../../ralph_loop.sh"
    run grep 'source.*notifications.sh' "$script"
    assert_success
}

@test "NOTIFICATIONS_ENABLED config exists in ralphrc template" {
    local template="${BATS_TEST_DIRNAME}/../../templates/ralphrc.template"
    run grep 'NOTIFICATIONS_ENABLED' "$template"
    assert_success
}
