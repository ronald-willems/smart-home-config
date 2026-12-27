#!/usr/bin/env bash
# Show recent Home Assistant Core log lines. Read-only.
# Credentials and email addresses are masked on a best-effort basis; still filter to what you need.
#
# Usage:
#   ./scripts/ha-logs.sh [--lines N] [--all] [search text]
#   ./scripts/ha-logs.sh -h     show this help
#
#   search text    only lines containing this text (case-insensitive)
#   --lines N      print at most the last N matching lines (default 50)
#   --all          include INFO/DEBUG lines (default: hide them)
#
# Example:
#   ./scripts/ha-logs.sh tuya
#
# Reads ha_api_url from deploy.local.yaml and ha_api_token from secrets.yaml.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

LINES_MAX=50 ALL=0 SEARCH=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) show_help "$0"; exit 0 ;;
    --lines) LINES_MAX="${2:?--lines needs a number}"; shift 2 ;;
    --all) ALL=1; shift ;;
    -*) echo "Unknown option: $1" >&2; exit 1 ;;
    *) SEARCH="$1"; shift ;;
  esac
done
[[ "$LINES_MAX" =~ ^[0-9]+$ ]] || { echo "--lines needs a number, got: $LINES_MAX" >&2; exit 1; }
ha_init

# Home Assistant OS keeps the log in the system journal (Supervisor); other installs serve a log file.
if ! LOG="$(ha_api GET "/api/hassio/core/logs/latest?lines=20000" 2>/dev/null)"; then
  LOG="$(ha_api GET /api/error_log)"
fi

printf '%s\n' "$LOG" \
  | sed $'s/\x1b\\[[0-9;]*m//g' \
  | { if [[ $ALL -eq 1 ]]; then cat; else grep -vE ' (INFO|DEBUG) \(' || true; fi; } \
  | { if [[ -n "$SEARCH" ]]; then grep -iF -- "$SEARCH" || echo "No matching log lines for: $SEARCH" >&2; else cat; fi; } \
  | tail -n "$LINES_MAX" \
  | redact
