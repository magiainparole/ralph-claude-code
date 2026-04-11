#!/bin/bash
# Mock Claude CLI for E2E testing (Issue #225)
# Simulates Claude Code CLI responses without API calls
#
# Behavior controlled by MOCK_CLAUDE_MODE environment variable:
#   - "complete"    : Normal completion after MOCK_CLAUDE_LOOPS loops (default: 3)
#   - "stuck"       : Never makes progress (triggers circuit breaker)
#   - "permission"  : Simulates permission denial
#   - "error"       : Always returns errors
#   - "timeout"     : Simulates slow execution (sleep)
#   - "api_limit"   : Simulates 5-hour API limit
#
# Environment variables:
#   MOCK_CLAUDE_MODE          - Behavior mode (default: "complete")
#   MOCK_CLAUDE_LOOPS         - Loops before completion (default: 3)
#   MOCK_CLAUDE_LOOP_COUNTER  - File to track loop count across invocations

MOCK_MODE="${MOCK_CLAUDE_MODE:-complete}"
MOCK_MAX_LOOPS="${MOCK_CLAUDE_LOOPS:-3}"
MOCK_COUNTER_FILE="${MOCK_CLAUDE_LOOP_COUNTER:-/tmp/mock_claude_counter}"

# Initialize or read loop counter
if [[ -f "$MOCK_COUNTER_FILE" ]]; then
    CURRENT_LOOP=$(cat "$MOCK_COUNTER_FILE")
else
    CURRENT_LOOP=0
fi
CURRENT_LOOP=$((CURRENT_LOOP + 1))
echo "$CURRENT_LOOP" > "$MOCK_COUNTER_FILE"

# Parse arguments to find output format
OUTPUT_FORMAT="json"
for arg in "$@"; do
    if [[ "$arg" == "json" ]]; then
        OUTPUT_FORMAT="json"
    elif [[ "$arg" == "text" ]]; then
        OUTPUT_FORMAT="text"
    fi
done

case "$MOCK_MODE" in
    complete)
        if [[ $CURRENT_LOOP -ge $MOCK_MAX_LOOPS ]]; then
            # Final loop — signal completion
            if [[ "$OUTPUT_FORMAT" == "json" ]]; then
                cat << 'JSONEOF'
{
  "type": "result",
  "result": "All tasks complete. Project is ready for review.\n\nRALPH_STATUS:\nSTATUS: COMPLETE\nEXIT_SIGNAL: true\nWORK_TYPE: implementation\nFILES_MODIFIED: 3",
  "is_error": false,
  "session_id": "mock-session-001"
}
JSONEOF
            else
                echo "All tasks complete. Project is ready for review."
                echo ""
                echo "RALPH_STATUS:"
                echo "STATUS: COMPLETE"
                echo "EXIT_SIGNAL: true"
            fi
        else
            # Progress loop — work done but not finished
            echo "mock_file_${CURRENT_LOOP}.txt" > "mock_file_${CURRENT_LOOP}.txt"
            git add "mock_file_${CURRENT_LOOP}.txt" 2>/dev/null
            git commit -m "mock: loop $CURRENT_LOOP work" 2>/dev/null

            if [[ "$OUTPUT_FORMAT" == "json" ]]; then
                cat << JSONEOF
{
  "type": "result",
  "result": "Implemented feature $CURRENT_LOOP of $MOCK_MAX_LOOPS.\n\nRALPH_STATUS:\nSTATUS: IN_PROGRESS\nEXIT_SIGNAL: false\nWORK_TYPE: implementation\nFILES_MODIFIED: 1",
  "is_error": false,
  "session_id": "mock-session-001"
}
JSONEOF
            else
                echo "Implemented feature $CURRENT_LOOP of $MOCK_MAX_LOOPS."
                echo ""
                echo "RALPH_STATUS:"
                echo "STATUS: IN_PROGRESS"
                echo "EXIT_SIGNAL: false"
            fi
        fi
        ;;

    stuck)
        # No file changes, no progress — should trigger circuit breaker
        if [[ "$OUTPUT_FORMAT" == "json" ]]; then
            cat << 'JSONEOF'
{
  "type": "result",
  "result": "Analyzing codebase structure...\nReading documentation...\nNo changes needed at this time.",
  "is_error": false,
  "session_id": "mock-session-stuck"
}
JSONEOF
        else
            echo "Analyzing codebase structure..."
            echo "No changes needed at this time."
        fi
        ;;

    permission)
        # Simulate permission denial
        if [[ "$OUTPUT_FORMAT" == "json" ]]; then
            cat << 'JSONEOF'
{
  "type": "result",
  "result": "I need to run npm install but was denied permission.",
  "is_error": false,
  "session_id": "mock-session-perm",
  "permission_denials": ["Bash(npm install)"]
}
JSONEOF
        else
            echo "Permission denied: Bash(npm install)"
        fi
        ;;

    error)
        # Simulate error
        echo "Error: Something went wrong" >&2
        exit 1
        ;;

    timeout)
        # Simulate long execution
        sleep 300
        ;;

    api_limit)
        # Simulate API 5-hour limit
        if [[ "$OUTPUT_FORMAT" == "json" ]]; then
            cat << 'JSONEOF'
{
  "type": "result",
  "subtype": "rate_limit_event",
  "rate_limit_event": {
    "type": "rate_limit",
    "status": "rejected",
    "message": "You have exceeded your 5-hour usage limit."
  }
}
JSONEOF
        else
            echo "Error: You've reached your 5-hour usage limit for Claude."
        fi
        exit 2
        ;;
esac

exit 0
