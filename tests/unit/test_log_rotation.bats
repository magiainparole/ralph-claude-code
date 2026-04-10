#!/usr/bin/env bats
# Unit tests for log rotation feature (Issue #18)

load '../helpers/test_helper'

setup() {
    TEST_DIR="$(mktemp -d)"
    cd "$TEST_DIR"

    export RALPH_DIR=".ralph"
    export LOG_DIR="$RALPH_DIR/logs"
    mkdir -p "$LOG_DIR"

    # Source the log rotation library
    source "${BATS_TEST_DIRNAME}/../../lib/log_rotation.sh"
}

teardown() {
    if [[ -n "$TEST_DIR" && -d "$TEST_DIR" ]]; then
        rm -rf "$TEST_DIR"
    fi
}

# ==========================================================================
# get_file_size tests
# ==========================================================================

@test "get_file_size returns 0 for non-existent file" {
    run get_file_size "/nonexistent/file"
    assert_success
    assert_output "0"
}

@test "get_file_size returns correct size for existing file" {
    echo -n "hello" > "$LOG_DIR/test.log"
    run get_file_size "$LOG_DIR/test.log"
    assert_success
    [[ "$output" -eq 5 ]]
}

@test "get_file_size returns correct size for large file" {
    dd if=/dev/zero of="$LOG_DIR/big.log" bs=1024 count=100 2>/dev/null
    run get_file_size "$LOG_DIR/big.log"
    assert_success
    [[ "$output" -ge 102400 ]]
}

# ==========================================================================
# rotate_log_file tests
# ==========================================================================

@test "rotate_log_file does nothing for files under threshold" {
    echo "small log" > "$LOG_DIR/test.log"
    run rotate_log_file "$LOG_DIR/test.log" 1048576 5
    assert_success
    # Original file should still exist
    [[ -f "$LOG_DIR/test.log" ]]
    # No rotated files
    [[ ! -f "$LOG_DIR/test.log.1" ]]
}

@test "rotate_log_file rotates file exceeding threshold" {
    # Create a file larger than 100 bytes threshold
    dd if=/dev/zero of="$LOG_DIR/test.log" bs=1 count=200 2>/dev/null
    run rotate_log_file "$LOG_DIR/test.log" 100 5
    assert_success
    # Original should be moved to .1
    [[ -f "$LOG_DIR/test.log.1" ]]
    # Original path should be gone (moved)
    [[ ! -f "$LOG_DIR/test.log" ]]
}

@test "rotate_log_file shifts existing rotated files" {
    # Create existing rotated files
    echo "rotation 1" > "$LOG_DIR/test.log.1"
    echo "rotation 2" > "$LOG_DIR/test.log.2"
    # Create current file exceeding threshold
    dd if=/dev/zero of="$LOG_DIR/test.log" bs=1 count=200 2>/dev/null

    run rotate_log_file "$LOG_DIR/test.log" 100 5
    assert_success

    # Files should have shifted
    [[ -f "$LOG_DIR/test.log.1" ]]  # was test.log
    [[ -f "$LOG_DIR/test.log.2" ]]  # was test.log.1
    [[ -f "$LOG_DIR/test.log.3" ]]  # was test.log.2
}

@test "rotate_log_file deletes oldest when max_files exceeded" {
    # Create max rotated files (max=3)
    echo "old 1" > "$LOG_DIR/test.log.1"
    echo "old 2" > "$LOG_DIR/test.log.2"
    echo "old 3" > "$LOG_DIR/test.log.3"
    # Create current file exceeding threshold
    dd if=/dev/zero of="$LOG_DIR/test.log" bs=1 count=200 2>/dev/null

    run rotate_log_file "$LOG_DIR/test.log" 100 3
    assert_success

    # .3 (oldest) should have been deleted before shift
    [[ -f "$LOG_DIR/test.log.1" ]]
    [[ -f "$LOG_DIR/test.log.2" ]]
    [[ -f "$LOG_DIR/test.log.3" ]]
    # No .4 should exist
    [[ ! -f "$LOG_DIR/test.log.4" ]]
}

@test "rotate_log_file handles non-existent file gracefully" {
    run rotate_log_file "$LOG_DIR/nonexistent.log" 100 5
    assert_success
}

# ==========================================================================
# rotate_logs tests
# ==========================================================================

@test "rotate_logs returns 0 for missing directory" {
    run rotate_logs "/nonexistent/dir" 100 5
    assert_success
    assert_output "0"
}

@test "rotate_logs returns 0 when no files exceed threshold" {
    echo "small" > "$LOG_DIR/test1.log"
    echo "small" > "$LOG_DIR/test2.log"
    run rotate_logs "$LOG_DIR" 1048576 5
    assert_success
    assert_output "0"
}

@test "rotate_logs rotates files exceeding threshold" {
    dd if=/dev/zero of="$LOG_DIR/big1.log" bs=1 count=200 2>/dev/null
    dd if=/dev/zero of="$LOG_DIR/big2.log" bs=1 count=200 2>/dev/null
    echo "small" > "$LOG_DIR/small.log"

    run rotate_logs "$LOG_DIR" 100 5
    assert_success
    # Should report 2 rotated files
    assert_output "2"
}

@test "rotate_logs does not rotate already-rotated .log.N files" {
    # Create a .log.1 file that's large - should NOT be rotated
    dd if=/dev/zero of="$LOG_DIR/test.log.1" bs=1 count=200 2>/dev/null
    # Only .log files are candidates
    echo "small" > "$LOG_DIR/test.log"

    run rotate_logs "$LOG_DIR" 100 5
    assert_success
    assert_output "0"
}

# ==========================================================================
# Configuration tests
# ==========================================================================

@test "default MAX_LOG_SIZE_BYTES is 10MB" {
    unset MAX_LOG_SIZE_BYTES
    source "${BATS_TEST_DIRNAME}/../../lib/log_rotation.sh"
    [[ "$MAX_LOG_SIZE_BYTES" -eq 10485760 ]]
}

@test "default MAX_LOG_FILES is 5" {
    unset MAX_LOG_FILES
    source "${BATS_TEST_DIRNAME}/../../lib/log_rotation.sh"
    [[ "$MAX_LOG_FILES" -eq 5 ]]
}

@test "MAX_LOG_SIZE_BYTES can be overridden" {
    export MAX_LOG_SIZE_BYTES=5242880
    source "${BATS_TEST_DIRNAME}/../../lib/log_rotation.sh"
    [[ "$MAX_LOG_SIZE_BYTES" -eq 5242880 ]]
}
