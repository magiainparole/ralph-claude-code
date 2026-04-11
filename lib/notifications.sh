#!/bin/bash
# Desktop Notifications Component for Ralph (Issue #22)
# Cross-platform notifications for loop completion, errors, circuit breaker events

# Configuration
NOTIFICATIONS_ENABLED="${NOTIFICATIONS_ENABLED:-true}"

# Detect notification command available on this platform
detect_notify_cmd() {
    if [[ "$NOTIFICATIONS_ENABLED" != "true" ]]; then
        echo "none"
        return
    fi

    local os_type
    os_type=$(uname -s 2>/dev/null || echo "Unknown")

    case "$os_type" in
        Linux)
            if command -v notify-send &>/dev/null; then
                echo "notify-send"
            else
                echo "none"
            fi
            ;;
        Darwin)
            # macOS — osascript is always available
            echo "osascript"
            ;;
        MINGW*|MSYS*|CYGWIN*)
            # Windows Git Bash — use PowerShell toast
            if command -v powershell.exe &>/dev/null; then
                echo "powershell"
            else
                echo "none"
            fi
            ;;
        *)
            echo "none"
            ;;
    esac
}

# Send a desktop notification
# Usage: send_notification <title> <message> [urgency]
# urgency: low, normal, critical (default: normal)
send_notification() {
    local title="$1"
    local message="$2"
    local urgency="${3:-normal}"

    if [[ "$NOTIFICATIONS_ENABLED" != "true" ]]; then
        return 0
    fi

    local cmd
    cmd=$(detect_notify_cmd)

    case "$cmd" in
        notify-send)
            notify-send -u "$urgency" "$title" "$message" 2>/dev/null || true
            ;;
        osascript)
            osascript -e "display notification \"$message\" with title \"$title\"" 2>/dev/null || true
            ;;
        powershell)
            powershell.exe -NoProfile -Command "
                [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType = WindowsRuntime] | Out-Null
                [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom, ContentType = WindowsRuntime] | Out-Null
                \$xml = New-Object Windows.Data.Xml.Dom.XmlDocument
                \$xml.LoadXml('<toast><visual><binding template=\"ToastText02\"><text id=\"1\">$title</text><text id=\"2\">$message</text></binding></visual></toast>')
                [Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('Ralph').Show(\$xml)
            " 2>/dev/null || true
            ;;
        none)
            # No notification system available — silent fallback
            return 0
            ;;
    esac
}

# Pre-built notification helpers for common Ralph events

notify_loop_complete() {
    local loop_number=$1
    local exit_reason=${2:-"project_complete"}
    send_notification "Ralph Complete" "Loop #$loop_number finished — $exit_reason" "normal"
}

notify_circuit_breaker() {
    local state=${1:-"OPEN"}
    send_notification "Ralph Circuit Breaker" "Circuit breaker is now $state" "critical"
}

notify_error() {
    local message=${1:-"An error occurred"}
    send_notification "Ralph Error" "$message" "critical"
}

notify_api_limit() {
    send_notification "Ralph API Limit" "5-hour API limit reached. Waiting for reset." "critical"
}

notify_permission_denied() {
    local commands=${1:-"unknown"}
    send_notification "Ralph Permission Denied" "Denied commands: $commands. Update ALLOWED_TOOLS." "critical"
}
