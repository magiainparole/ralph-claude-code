#!/usr/bin/env bats
# Unit tests for metrics & analytics feature (Issue #21)

load '../helpers/test_helper'

setup() {
    TEST_DIR="$(mktemp -d)"
    cd "$TEST_DIR"

    export RALPH_DIR=".ralph"
    mkdir -p "$RALPH_DIR"

    source "${BATS_TEST_DIRNAME}/../../lib/metrics.sh"
}

teardown() {
    if [[ -n "$TEST_DIR" && -d "$TEST_DIR" ]]; then
        rm -rf "$TEST_DIR"
    fi
}

# ==========================================================================
# track_metrics tests
# ==========================================================================

@test "track_metrics creates metrics.jsonl file" {
    track_metrics 1 45 true 3 "" 2
    [[ -f "$METRICS_FILE" ]]
}

@test "track_metrics writes valid JSON Lines" {
    track_metrics 1 45 true 3 "" 2
    track_metrics 2 52 true 4 "" 1

    # Each line should be valid JSON
    local line_count=0
    while IFS= read -r line; do
        echo "$line" | jq -e . >/dev/null 2>&1
        line_count=$((line_count + 1))
    done < "$METRICS_FILE"
    [[ $line_count -eq 2 ]]
}

@test "track_metrics records correct fields" {
    track_metrics 5 120 true 10 "" 3

    local entry=$(tail -1 "$METRICS_FILE")
    local loop=$(echo "$entry" | jq '.loop')
    local duration=$(echo "$entry" | jq '.duration')
    local success=$(echo "$entry" | jq '.success')
    local calls=$(echo "$entry" | jq '.calls')
    local files=$(echo "$entry" | jq '.files_modified')

    [[ "$loop" -eq 5 ]]
    [[ "$duration" -eq 120 ]]
    [[ "$success" == "true" ]]
    [[ "$calls" -eq 10 ]]
    [[ "$files" -eq 3 ]]
}

@test "track_metrics records failure correctly" {
    track_metrics 3 30 false 5 "error" 0

    local entry=$(tail -1 "$METRICS_FILE")
    local success=$(echo "$entry" | jq '.success')
    local reason=$(echo "$entry" | jq -r '.exit_reason')

    [[ "$success" == "false" ]]
    [[ "$reason" == "error" ]]
}

@test "track_metrics includes timestamp" {
    track_metrics 1 10 true 1 "" 0

    local ts=$(tail -1 "$METRICS_FILE" | jq -r '.timestamp')
    # Timestamp should not be empty or null
    [[ -n "$ts" && "$ts" != "null" ]]
}

# ==========================================================================
# get_metrics_summary tests
# ==========================================================================

@test "get_metrics_summary returns zeros for empty file" {
    run get_metrics_summary "/nonexistent/file"
    assert_success

    local total=$(echo "$output" | jq '.total_loops')
    [[ "$total" -eq 0 ]]
}

@test "get_metrics_summary calculates correct totals" {
    track_metrics 1 40 true 3 "" 2
    track_metrics 2 50 true 4 "" 1
    track_metrics 3 30 false 2 "error" 0

    local summary=$(get_metrics_summary)
    local total=$(echo "$summary" | jq '.total_loops')
    local success=$(echo "$summary" | jq '.successful')
    local failed=$(echo "$summary" | jq '.failed')
    local total_calls=$(echo "$summary" | jq '.total_calls')
    local total_files=$(echo "$summary" | jq '.total_files_modified')

    [[ "$total" -eq 3 ]]
    [[ "$success" -eq 2 ]]
    [[ "$failed" -eq 1 ]]
    [[ "$total_calls" -eq 9 ]]
    [[ "$total_files" -eq 3 ]]
}

@test "get_metrics_summary calculates average duration" {
    track_metrics 1 40 true 1 "" 0
    track_metrics 2 60 true 1 "" 0

    local summary=$(get_metrics_summary)
    local avg=$(echo "$summary" | jq '.avg_duration')
    # Average of 40 and 60 = 50
    [[ "$avg" == "50" || "$avg" == "50.0" ]]
}

# ==========================================================================
# display_metrics_summary tests
# ==========================================================================

@test "display_metrics_summary shows 'no metrics' for empty file" {
    run display_metrics_summary "/nonexistent/file"
    assert_success
    [[ "$output" == *"No metrics"* ]]
}

@test "display_metrics_summary shows formatted output" {
    track_metrics 1 45 true 3 "" 2
    track_metrics 2 55 false 4 "error" 0

    run display_metrics_summary
    assert_success
    [[ "$output" == *"RALPH SESSION METRICS"* ]]
    [[ "$output" == *"Total loops"* ]]
    [[ "$output" == *"2"* ]]
}

# ==========================================================================
# reset_metrics tests
# ==========================================================================

@test "reset_metrics archives existing metrics file" {
    track_metrics 1 45 true 3 "" 2
    [[ -f "$METRICS_FILE" ]]

    reset_metrics
    # Original should be gone
    [[ ! -f "$METRICS_FILE" ]]
    # Archive should exist
    local archive_count=$(ls "$RALPH_DIR/metrics_archive/" 2>/dev/null | wc -l)
    [[ "$archive_count" -ge 1 ]]
}

@test "reset_metrics handles missing file gracefully" {
    run reset_metrics
    assert_success
}

# ==========================================================================
# CLI integration tests
# ==========================================================================

@test "--stats flag exists in help text" {
    local script="${BATS_TEST_DIRNAME}/../../ralph_loop.sh"
    run grep '\-\-stats' "$script"
    assert_success
}

@test "--stats-json flag exists in ralph_loop.sh" {
    local script="${BATS_TEST_DIRNAME}/../../ralph_loop.sh"
    run grep 'stats-json' "$script"
    assert_success
}
