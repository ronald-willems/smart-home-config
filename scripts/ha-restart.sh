#!/usr/bin/env bash
# Check the configuration, restart Home Assistant, and wait until it is running again.
# Does not restart when the configuration is invalid.
#
# Usage:
#   ./scripts/ha-restart.sh        check, restart, wait (up to 5 minutes)
#   ./scripts/ha-restart.sh -h     show this help
#
# Reads ha_api_url from deploy.local.yaml and ha_api_token from secrets.yaml.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then show_help "$0"; exit 0; fi
ha_init

"$ROOT/scripts/ha-check-config.sh" || { echo "Not restarting: the configuration check failed." >&2; exit 1; }

# Prints RUNNING, STARTING, STOPPING, ..., or DOWN when unreachable.
_state() {
  local body
  body="$(HA_TIMEOUT=5 ha_api GET /api/config 2>/dev/null)" || { echo DOWN; return 0; }
  jq -r '.state // "UNKNOWN"' <<< "$body" 2>/dev/null || echo UNKNOWN
}

echo "Restarting Home Assistant..."
rc=0
ha_api POST /api/services/homeassistant/restart '{}' >/dev/null 2>&1 || rc=$?
# Home Assistant often drops this connection while shutting down (curl exit 52 or 56), so the exit code
# says little. What counts is whether it goes down and comes back.
SECONDS=0
until [[ "$(_state)" != "RUNNING" ]]; do
  if [[ $SECONDS -ge 60 ]]; then
    echo "Home Assistant did not go down within 60 seconds (restart call exit code $rc)." >&2
    exit 1
  fi
  sleep 1
done
until [[ "$(_state)" == "RUNNING" ]]; do
  if [[ $SECONDS -ge 300 ]]; then
    echo "Home Assistant is not running after 5 minutes. Check it by hand." >&2
    exit 1
  fi
  sleep 2
done
echo "Home Assistant is running again after ${SECONDS} seconds."
