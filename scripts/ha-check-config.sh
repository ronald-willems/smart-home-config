#!/usr/bin/env bash
# Check the configuration that is on the Home Assistant server now (same as Developer Tools -> YAML -> Check).
# Changes nothing. Run it after deploying and before restarting. Exit code 1 means the configuration is invalid.
#
# Usage:
#   ./scripts/ha-check-config.sh
#   ./scripts/ha-check-config.sh -h     show this help
#
# Reads ha_api_url from deploy.local.yaml and ha_api_token from secrets.yaml.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then show_help "$0"; exit 0; fi
ha_init

RESPONSE="$(HA_TIMEOUT=180 ha_api POST /api/config/core/check_config)"
jq -r '"Configuration: \(.result)",
  (if (.errors // "") != "" then "Errors:\n\(.errors)" else empty end),
  (if (.warnings // "") != "" then "Warnings:\n\(.warnings)" else empty end)' <<< "$RESPONSE" | redact
[[ "$(jq -r .result <<< "$RESPONSE")" == "valid" ]]
