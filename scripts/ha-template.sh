#!/usr/bin/env bash
# Render a Jinja template via the Home Assistant /api/template endpoint.
# Use this to test template logic before deploying to configuration.yaml.
#
# Usage:
#   ./scripts/ha-template.sh '<jinja template>'          inline template
#   ./scripts/ha-template.sh -                           read template from stdin
#   ./scripts/ha-template.sh -h                          show this help
#
# Examples:
#   ./scripts/ha-template.sh '{{ states("sensor.magister_child1_slug_status") }}'
#   echo '{{ now() }}' | ./scripts/ha-template.sh -
#
# Reads ha_api_url from deploy.local.yaml (default http://homeassistant.local:8123).
# Reads ha_api_token from secrets.yaml.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEPLOY="$ROOT/deploy.local.yaml"
SECRETS="$ROOT/secrets.yaml"

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
fi

if [[ ! -f "$SECRETS" ]]; then
  echo "Missing secrets.yaml — copy from secrets.yaml.example and fill values." >&2; exit 1
fi

_get_scalar() {
  local file="$1" key="$2" line rest
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "${line//[[:space:]]/}" ]] && continue
    [[ "$line" =~ ^[[:space:]]*# ]] && continue
    if [[ "$line" =~ ^[[:space:]]*${key}:[[:space:]]*(.*)$ ]]; then
      rest="${BASH_REMATCH[1]}"; rest="${rest//$'\r'/}"; rest="${rest%%#*}"
      rest="${rest#"${rest%%[![:space:]]*}"}"; rest="${rest%"${rest##*[![:space:]]}"}"
      [[ "$rest" == \"*\" ]] && rest="${rest#\"}" && rest="${rest%\"}"
      [[ "$rest" == \'*\' ]] && rest="${rest#\'}" && rest="${rest%\'}"
      printf '%s' "$rest"; return 0
    fi
  done < "$file"
}

HA_URL="${HA_API_URL:-}"
[[ -z "$HA_URL" && -f "$DEPLOY" ]] && HA_URL="$(_get_scalar "$DEPLOY" ha_api_url)"
HA_URL="${HA_URL:-http://homeassistant.local:8123}"

HA_TOKEN="${HA_API_TOKEN:-$(_get_scalar "$SECRETS" ha_api_token)}"
if [[ -z "$HA_TOKEN" ]]; then
  echo "ha_api_token missing from secrets.yaml." >&2; exit 1
fi

if [[ $# -eq 0 ]]; then
  echo "Usage: ha-template.sh '<jinja template>' | -" >&2; exit 1
fi

if [[ "$1" == "-" ]]; then
  TMPL=$(cat)
else
  TMPL="$1"
fi

# jq encodes the template string safely so special chars (quotes, newlines) survive JSON encoding.
PAYLOAD=$(jq -n --arg t "$TMPL" '{"template": $t}')

curl -fsS \
  -H "Authorization: Bearer ${HA_TOKEN}" \
  -H "Content-Type: application/json" \
  -X POST \
  -d "$PAYLOAD" \
  "${HA_URL%/}/api/template"
echo
