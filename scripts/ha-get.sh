#!/usr/bin/env bash
# Read Home Assistant entity state and attributes, or trigger homeassistant.update_entity.
#
# Usage:
#   ./scripts/ha-get.sh <entity_id>               print full JSON for entity
#   ./scripts/ha-get.sh <entity_id> <jq_filter>   apply jq filter, e.g. .state  or  .attributes.afspraken_vandaag
#   ./scripts/ha-get.sh --update-entity <entity_id>   POST homeassistant.update_entity (forces a sensor refresh)
#   ./scripts/ha-get.sh -h                         show this help
#
# Reads ha_api_url from deploy.local.yaml (default http://homeassistant.local:8123).
# Reads ha_api_token from secrets.yaml.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEPLOY="$ROOT/deploy.local.yaml"
SECRETS="$ROOT/secrets.yaml"

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  sed -n '2,10p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
fi

if [[ ! -f "$SECRETS" ]]; then
  echo "Missing secrets.yaml — copy from secrets.yaml.example and fill values." >&2; exit 1
fi

# Minimal YAML scalar reader (key: value, no nesting, strips comments/quotes/whitespace).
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

if [[ "${1:-}" == "--update-entity" ]]; then
  ENTITY="${2:-}"
  if [[ -z "$ENTITY" ]]; then
    echo "Usage: ha-get.sh --update-entity <entity_id>" >&2; exit 1
  fi
  curl -fsS \
    -H "Authorization: Bearer ${HA_TOKEN}" \
    -H "Content-Type: application/json" \
    -X POST \
    -d "{\"entity_id\": \"${ENTITY}\"}" \
    "${HA_URL%/}/api/services/homeassistant/update_entity"
  echo "update_entity: ${ENTITY}"
  exit 0
fi

ENTITY="${1:-}"
if [[ -z "$ENTITY" ]]; then
  echo "Usage: ha-get.sh <entity_id> [jq_filter] | --update-entity <entity_id>" >&2; exit 1
fi
JQ_FILTER="${2:-}"

RESPONSE=$(curl -fsS \
  -H "Authorization: Bearer ${HA_TOKEN}" \
  "${HA_URL%/}/api/states/${ENTITY}")

if [[ -n "$JQ_FILTER" ]]; then
  echo "$RESPONSE" | jq -r "$JQ_FILTER"
else
  echo "$RESPONSE" | jq .
fi
