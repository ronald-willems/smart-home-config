#!/usr/bin/env bash
# Render a Jinja template on the live Home Assistant. Use it to test template logic before deploying.
# When a template fails, Home Assistant's error message is shown.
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
# Reads ha_api_url from deploy.local.yaml and ha_api_token from secrets.yaml.
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"

case "${1:-}" in
  -h|--help) show_help "$0"; exit 0 ;;
  "") show_help "$0" >&2; exit 1 ;;
  -) TMPL="$(cat)" ;;
  *) TMPL="$1" ;;
esac
ha_init

# jq encodes the template safely so quotes and newlines survive.
ha_api POST /api/template "$(jq -n --arg t "$TMPL" '{template: $t}')"
