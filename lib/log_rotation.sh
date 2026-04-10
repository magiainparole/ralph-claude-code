#!/bin/bash
# Log Rotation Component for Ralph
# Prevents unbounded log file growth by rotating old logs (Issue #18)

# Configuration defaults (overridable via .ralphrc or environment)
MAX_LOG_SIZE_BYTES="${MAX_LOG_SIZE_BYTES:-10485760}"  # 10MB default
MAX_LOG_FILES="${MAX_LOG_FILES:-5}"                    # Keep last 5 rotated files

# Get file size in bytes (cross-platform: Linux, macOS, Git Bash/MSYS)
get_file_size() {
    local file=$1
    if [[ ! -f "$file" ]]; then
        echo "0"
        return
    fi

    # wc -c is the most portable approach
    wc -c < "$file" 2>/dev/null | tr -d '[:space:]'
}

# Rotate a single log file if it exceeds the size threshold
# Creates numbered backups: file.log.1, file.log.2, ... file.log.N
# .log.1 is always the most recent rotation
rotate_log_file() {
    local file=$1
    local max_size="${2:-$MAX_LOG_SIZE_BYTES}"
    local max_files="${3:-$MAX_LOG_FILES}"

    if [[ ! -f "$file" ]]; then
        return 0
    fi

    local size
    size=$(get_file_size "$file")

    if [[ "$size" -lt "$max_size" ]]; then
        return 0
    fi

    # Shift existing rotated files: .log.4 -> .log.5, .log.3 -> .log.4, etc.
    # Delete the oldest if it exceeds max_files
    local i=$max_files
    while [[ $i -gt 0 ]]; do
        local prev=$((i - 1))
        if [[ $i -eq $max_files && -f "${file}.${i}" ]]; then
            rm -f "${file}.${i}"
        fi
        if [[ $prev -eq 0 ]]; then
            # .log -> .log.1
            if [[ -f "$file" ]]; then
                mv "$file" "${file}.1"
            fi
        else
            # .log.N-1 -> .log.N
            if [[ -f "${file}.${prev}" ]]; then
                mv "${file}.${prev}" "${file}.${i}"
            fi
        fi
        i=$((i - 1))
    done

    return 0
}

# Rotate all log files in a directory that exceed the size threshold
rotate_logs() {
    local log_dir="${1:-.ralph/logs}"
    local max_size="${2:-$MAX_LOG_SIZE_BYTES}"
    local max_files="${3:-$MAX_LOG_FILES}"

    if [[ ! -d "$log_dir" ]]; then
        echo "0"
        return 0
    fi

    local rotated=0
    # Only rotate primary .log files, not already-rotated .log.N files
    for log_file in "$log_dir"/*.log; do
        [[ -f "$log_file" ]] || continue
        local size
        size=$(get_file_size "$log_file")
        if [[ "$size" -ge "$max_size" ]]; then
            rotate_log_file "$log_file" "$max_size" "$max_files"
            rotated=$((rotated + 1))
        fi
    done

    # Clean up orphaned rotated files that exceed max_files
    cleanup_old_rotations "$log_dir" "$max_files"

    if [[ $rotated -gt 0 ]]; then
        echo "$rotated"
    else
        echo "0"
    fi
}

# Remove rotated files that exceed the max_files limit
cleanup_old_rotations() {
    local log_dir=$1
    local max_files=${2:-$MAX_LOG_FILES}

    for base_log in "$log_dir"/*.log; do
        [[ -f "$base_log" ]] || continue
        local i=$((max_files + 1))
        # Remove any .log.N where N > max_files
        while [[ -f "${base_log}.${i}" ]]; do
            rm -f "${base_log}.${i}"
            i=$((i + 1))
        done
    done
}
