#!/usr/bin/env bash
# Show how entities changed over time, oldest first, in local time. Read-only.
#
# Usage:
#   ./scripts/ha-history.sh [--hours N] [--attr NAME]... <entity_id>...
#   ./scripts/ha-history.sh -h     show this help
#
#   --hours N      look back N hours (default 1, decimals allowed)
#   --attr NAME    also show this attribute, and list rows where only it changed; repeatable.
#                  Home Assistant does not record every attribute (light brightness and color are not kept);
#                  those show as "(not recorded)"
#
# Example (why did the light go off?):
#   ./scripts/ha-history.sh --hours 0.5 light.kamer_marlies automation.wake_up_light_kamer_marlies
#
# The first line per entity is its state at the start of the period, not a change.
# Reads ha_api_url from deploy.local.yaml and ha_api_token from secrets.yaml.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

HOURS=1 ATTRS="" ENTITIES=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -h|--help) show_help "$0"; exit 0 ;;
    --hours) HOURS="${2:?--hours needs a number}"; shift 2 ;;
    --attr) ATTRS="${ATTRS:+$ATTRS,}${2:?--attr needs a name}"; shift 2 ;;
    -*) echo "Unknown option: $1" >&2; exit 1 ;;
    *)
      [[ "$1" =~ ^[a-z0-9_]+\.[a-z0-9_]+$ ]] || { echo "Not an entity_id: $1" >&2; exit 1; }
      ENTITIES="${ENTITIES:+$ENTITIES,}$1"; shift ;;
  esac
done
[[ -n "$ENTITIES" ]] || { show_help "$0" >&2; exit 1; }
[[ "$HOURS" =~ ^[0-9]*\.?[0-9]+$ ]] || { echo "--hours needs a number, got: $HOURS" >&2; exit 1; }
ha_init

START="$(jq -rn --arg h "$HOURS" 'now - ($h | tonumber) * 3600 | floor | todate')"
END="$(jq -rn 'now | floor + 1 | todate')"
QUERY="filter_entity_id=${ENTITIES}&end_time=${END}&significant_changes_only=0"
[[ -z "$ATTRS" ]] && QUERY="${QUERY}&no_attributes"

RESPONSE="$(ha_api GET "/api/history/period/${START}?${QUERY}")"
jq -r --arg attrs "$ATTRS" '
  def local_time: sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z") | fromdateiso8601 | strflocaltime("%Y-%m-%d %H:%M:%S");
  ($attrs | split(",")) as $names
  | [.[][]] | sort_by(.last_updated)[]
  | . as $s
  | [($s.last_updated | local_time), $s.entity_id, $s.state]
    + [$names[] | "\(.)=\($s.attributes[.] | if . == null then "(not recorded)" else tostring end)"]
  | @tsv' <<< "$RESPONSE" \
  | awk -F '\t' '{ key = $2; row = $0; sub(/^[^\t]*\t/, "", row); if (last[key] != row) { gsub(/\t/, "  "); print } last[key] = row }'
[[ "$(jq '[.[][]] | length' <<< "$RESPONSE")" -gt 0 ]] || echo "No history found for: $ENTITIES" >&2
