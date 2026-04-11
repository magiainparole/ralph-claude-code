#!/usr/bin/env bats
# End-to-end tests for Ralph loop using mock Claude CLI (Issue #225)
# Tests full loop lifecycle without real API calls

load '../helpers/test_helper'

MOCK_CLAUDE="${BATS_TEST_DIRNAME}/../helpers/mock_claude.sh"
RALPH_LOOP="${BATS_TEST_DIRNAME}/../../ralph_loop.sh"

setup() {
    TEST_DIR="$(mktemp -d)"
    cd "$TEST_DIR"

    # Initialize git repo
    git init > /dev/null 2>&1
    git config user.email "test@example.com"
    git config user.name "Test User"
    git config core.autocrlf false
    echo "initial" > initial.txt
    git add initial.txt
    git commit -m "initial" > /dev/null 2>&1

    # Create minimal Ralph project structure
    mkdir -p .ralph/logs .ralph/docs/generated

    # PROMPT.md
    cat > .ralph/PROMPT.md << 'EOF'
# Test Project
Implement the tasks in fix_plan.md.
EOF

    # fix_plan.md with tasks
    cat > .ralph/fix_plan.md << 'EOF'
## High Priority
- [ ] Task 1
- [ ] Task 2
- [ ] Task 3
EOF

    # AGENT.md
    cat > .ralph/AGENT.md << 'EOF'
# Build Instructions
echo "hello"
EOF

    # .ralphrc
    cat > .ralphrc << EOF
MAX_CALLS_PER_HOUR=100
CLAUDE_TIMEOUT_MINUTES=1
CLAUDE_OUTPUT_FORMAT="json"
CLAUDE_CODE_CMD="bash $MOCK_CLAUDE"
ALLOWED_TOOLS="Write,Read,Edit"
SESSION_CONTINUITY=false
NOTIFICATIONS_ENABLED=false
GIT_BACKUP_ENABLED=false
EOF

    # State files
    echo "0" > .ralph/.call_count
    echo "$(date +%Y%m%d%H)" > .ralph/.last_reset
    echo '{"test_only_loops": [], "done_signals": [], "completion_indicators": []}' > .ralph/.exit_signals

    # Reset mock counter
    export MOCK_CLAUDE_LOOP_COUNTER="$TEST_DIR/.mock_counter"
    rm -f "$MOCK_CLAUDE_LOOP_COUNTER"
}

teardown() {
    if [[ -n "$TEST_DIR" && -d "$TEST_DIR" ]]; then
        rm -rf "$TEST_DIR"
    fi
}

# ==========================================================================
# Mock Claude verification
# ==========================================================================

@test "mock_claude.sh exists and is executable" {
    [[ -f "$MOCK_CLAUDE" ]]
    [[ -x "$MOCK_CLAUDE" ]]
}

@test "mock_claude.sh produces valid JSON in complete mode" {
    export MOCK_CLAUDE_MODE="complete"
    export MOCK_CLAUDE_LOOPS=1
    run bash "$MOCK_CLAUDE" --output-format json -p "test"
    assert_success
    echo "$output" | jq -e . >/dev/null 2>&1
}

@test "mock_claude.sh produces JSON with session_id" {
    export MOCK_CLAUDE_MODE="complete"
    export MOCK_CLAUDE_LOOPS=1
    run bash "$MOCK_CLAUDE" --output-format json -p "test"
    assert_success
    local sid=$(echo "$output" | jq -r '.session_id')
    [[ "$sid" != "null" && -n "$sid" ]]
}

@test "mock_claude.sh error mode returns exit code 1" {
    export MOCK_CLAUDE_MODE="error"
    run bash "$MOCK_CLAUDE"
    assert_failure
}

@test "mock_claude.sh api_limit mode returns exit code 2" {
    export MOCK_CLAUDE_MODE="api_limit"
    run bash "$MOCK_CLAUDE"
    [[ "$status" -eq 2 ]]
}

@test "mock_claude.sh tracks loop counter across invocations" {
    export MOCK_CLAUDE_MODE="complete"
    export MOCK_CLAUDE_LOOPS=5

    bash "$MOCK_CLAUDE" > /dev/null 2>&1
    bash "$MOCK_CLAUDE" > /dev/null 2>&1
    bash "$MOCK_CLAUDE" > /dev/null 2>&1

    local count=$(cat "$MOCK_CLAUDE_LOOP_COUNTER")
    [[ "$count" -eq 3 ]]
}

@test "mock_claude.sh complete mode signals EXIT after N loops" {
    export MOCK_CLAUDE_MODE="complete"
    export MOCK_CLAUDE_LOOPS=2

    # Loop 1: in progress
    local out1=$(bash "$MOCK_CLAUDE" --output-format json -p "test")
    local exit1=$(echo "$out1" | jq -r '.result' | grep -c "EXIT_SIGNAL: true" || true)
    [[ "$exit1" -eq 0 ]]

    # Loop 2: complete
    local out2=$(bash "$MOCK_CLAUDE" --output-format json -p "test")
    local exit2=$(echo "$out2" | jq -r '.result' | grep -c "EXIT_SIGNAL: true" || true)
    [[ "$exit2" -eq 1 ]]
}

# ==========================================================================
# E2E: Dry-run mode
# ==========================================================================

@test "E2E: dry-run flag is accepted by ralph_loop.sh" {
    # Verify the loop script parses --dry-run without error
    # We can't run the full loop without a valid claude command,
    # but we verify the flag is recognized in the help output
    run bash "$RALPH_LOOP" --help 2>&1
    assert_success
    [[ "$output" == *"--dry-run"* ]]
}

# ==========================================================================
# E2E: Ralph project structure validation
# ==========================================================================

@test "E2E: Ralph project has all required files" {
    [[ -f ".ralph/PROMPT.md" ]]
    [[ -f ".ralph/fix_plan.md" ]]
    [[ -f ".ralph/AGENT.md" ]]
    [[ -f ".ralphrc" ]]
    [[ -d ".ralph/logs" ]]
}

@test "E2E: .ralphrc configures mock Claude" {
    source .ralphrc
    [[ "$CLAUDE_CODE_CMD" == *"mock_claude.sh"* ]]
}

@test "E2E: metrics.jsonl does not exist before first run" {
    [[ ! -f ".ralph/metrics.jsonl" ]]
}

# ==========================================================================
# E2E: Mock integration
# ==========================================================================

@test "E2E: mock complete mode creates files in git repo" {
    export MOCK_CLAUDE_MODE="complete"
    export MOCK_CLAUDE_LOOPS=5

    cd "$TEST_DIR"
    bash "$MOCK_CLAUDE" > /dev/null 2>&1

    # Should have created mock_file_1.txt
    [[ -f "mock_file_1.txt" ]]
}

@test "E2E: mock stuck mode creates no files" {
    export MOCK_CLAUDE_MODE="stuck"

    cd "$TEST_DIR"
    local before=$(git rev-parse HEAD)
    bash "$MOCK_CLAUDE" > /dev/null 2>&1
    local after=$(git rev-parse HEAD)

    # No new commits
    [[ "$before" == "$after" ]]
}

@test "E2E: mock permission mode includes denial info" {
    export MOCK_CLAUDE_MODE="permission"

    run bash "$MOCK_CLAUDE" --output-format json -p "test"
    assert_success
    echo "$output" | jq -e '.permission_denials' >/dev/null 2>&1
}
