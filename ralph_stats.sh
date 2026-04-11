#!/bin/bash
# Ralph Stats - Metrics and analytics viewer (Issue #21)

set -e

SCRIPT_DIR="$(dirname "${BASH_SOURCE[0]}")"
RALPH_DIR=".ralph"

source "$SCRIPT_DIR/lib/metrics.sh"

# Check for --json flag
if [[ "${1:-}" == "--json" ]]; then
    get_metrics_summary
else
    display_metrics_summary
fi
