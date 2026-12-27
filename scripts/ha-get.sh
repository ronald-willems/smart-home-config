#!/usr/bin/env bash
# Read the current state and attributes of a Home Assistant entity.
#
# Usage:
#   ./scripts/ha-get.sh <entity_id>                    full JSON
#   ./scripts/ha-get.sh <entity_id> .state             single jq field
#   ./scripts/ha-get.sh --update-entity <entity_id>    force a refresh (write: homeassistant.update_entity)
#   ./scripts/ha-get.sh -h                             show this help
#
# Reads ha_api_url from deploy.local.yaml and ha_api_token from secrets.yaml.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

case "${1:-}" in
  -h|--help) show_help "$0"; exit 0 ;;
  "") show_help "$0" >&2; exit 1 ;;
esac
ha_init

if [[ "$1" == "--update-entity" ]]; then
  ENTITY="${2:?Usage: ha-get.sh --update-entity <entity_id>}"
  ha_api POST /api/services/homeassistant/update_entity "$(jq -n --arg e "$ENTITY" '{entity_id: $e}')"
  echo "update_entity: ${ENTITY}"
  exit 0
fi

RESPONSE="$(ha_api GET "/api/states/$1")"
jq -r "${2:-.}" <<< "$RESPONSE"
