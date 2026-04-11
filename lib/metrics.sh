#!/bin/bash
# Metrics & Analytics Component for Ralph (Issue #21)
# Tracks loop execution metrics in JSON Lines format

# Metrics file location
METRICS_FILE="${RALPH_DIR:-.ralph}/metrics.jsonl"

# Track metrics for a single loop iteration
# Usage: track_metrics <loop_number> <duration_seconds> <success> <calls_made> <exit_reason> <files_modified>
track_metrics() {
    local loop_number=${1:-0}
    local duration_seconds=${2:-0}
    local success=${3:-true}
    local calls_made=${4:-0}
    local exit_reason=${5:-""}
    local files_modified=${6:-0}

    local timestamp
    timestamp=$(date -Iseconds 2>/dev/null || date '+%Y-%m-%dT%H:%M:%S')

    # Write JSON Lines entry
    jq -n -c \
        --arg ts "$timestamp" \
        --argjson loop "$loop_number" \
        --argjson duration "$duration_seconds" \
        --argjson success "$success" \
        --argjson calls "$calls_made" \
        --arg reason "$exit_reason" \
        --argjson files "$files_modified" \
        '{
            timestamp: $ts,
            loop: $loop,
            duration: $duration,
            success: $success,
            calls: $calls,
            exit_reason: $reason,
            files_modified: $files
        }' >> "$METRICS_FILE"
}

# Get metrics summary from metrics.jsonl
# Returns JSON object with aggregated stats
get_metrics_summary() {
    local metrics_file="${1:-$METRICS_FILE}"

    if [[ ! -f "$metrics_file" ]] || [[ ! -s "$metrics_file" ]]; then
        echo '{"total_loops":0,"successful":0,"failed":0,"avg_duration":0,"total_calls":0,"total_files_modified":0}'
        return 0
    fi

    jq -s '{
        total_loops: length,
        successful: [.[] | select(.success == true)] | length,
        failed: [.[] | select(.success == false)] | length,
        avg_duration: (if length > 0 then ([.[].duration] | add / length | . * 10 | round / 10) else 0 end),
        total_calls: ([.[].calls] | add // 0),
        total_files_modified: ([.[].files_modified] | add // 0),
        first_loop: (sort_by(.timestamp) | first | .timestamp // ""),
        last_loop: (sort_by(.timestamp) | last | .timestamp // "")
    }' "$metrics_file" 2>/dev/null || echo '{"error":"failed to parse metrics"}'
}

# Display formatted metrics summary to terminal
display_metrics_summary() {
    local summary
    summary=$(get_metrics_summary "$@")

    local total=$(echo "$summary" | jq -r '.total_loops')
    local success=$(echo "$summary" | jq -r '.successful')
    local failed=$(echo "$summary" | jq -r '.failed')
    local avg_dur=$(echo "$summary" | jq -r '.avg_duration')
    local total_calls=$(echo "$summary" | jq -r '.total_calls')
    local total_files=$(echo "$summary" | jq -r '.total_files_modified')

    if [[ "$total" -eq 0 ]]; then
        echo "No metrics recorded yet."
        return 0
    fi

    local success_rate=0
    if [[ "$total" -gt 0 ]]; then
        success_rate=$(( (success * 100) / total ))
    fi

    echo ""
    echo "╔════════════════════════════════════════╗"
    echo "║         RALPH SESSION METRICS          ║"
    echo "╠════════════════════════════════════════╣"
    printf "║  Total loops:      %-19s║\n" "$total"
    printf "║  Successful:       %-19s║\n" "$success ($success_rate%%)"
    printf "║  Failed:           %-19s║\n" "$failed"
    printf "║  Avg duration:     %-19s║\n" "${avg_dur}s"
    printf "║  Total API calls:  %-19s║\n" "$total_calls"
    printf "║  Files modified:   %-19s║\n" "$total_files"
    echo "╚════════════════════════════════════════╝"
    echo ""
}

# Reset metrics (for new session)
reset_metrics() {
    local metrics_file="${1:-$METRICS_FILE}"
    if [[ -f "$metrics_file" ]]; then
        # Archive old metrics before reset
        local archive_dir="${RALPH_DIR:-.ralph}/metrics_archive"
        mkdir -p "$archive_dir"
        local archive_name="metrics_$(date '+%Y%m%d_%H%M%S').jsonl"
        mv "$metrics_file" "$archive_dir/$archive_name"
    fi
}
