#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
DEPLOY="$ROOT/deploy.local.yaml"
EXAMPLE="$ROOT/deploy.local.yaml.example"

if [[ ! -f "$DEPLOY" ]]; then
  echo "Missing deploy.local.yaml — copy from deploy.local.yaml.example and set ota_device." >&2
  echo "  cp \"$EXAMPLE\" \"$DEPLOY\"" >&2
  exit 1
fi

# Minimal "YAML": one scalar per line, `key: value`. Blank lines and # comments OK.
# No lists, no multiline values — see deploy.local.yaml.example.
_deploy_get_scalar() {
  local file="$1" key="$2"
  local line rest
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -z "${line//[[:space:]]/}" ]] && continue
    [[ "$line" =~ ^[[:space:]]*# ]] && continue
    if [[ "$line" =~ ^[[:space:]]*${key}:[[:space:]]*(.*)$ ]]; then
      rest="${BASH_REMATCH[1]}"
      rest="${rest//$'\r'/}"
      rest="${rest%%#*}"
      rest="${rest#"${rest%%[![:space:]]*}"}"
      rest="${rest%"${rest##*[![:space:]]}"}"
      if [[ "$rest" == \"*\" ]]; then
        rest="${rest#\"}"
        rest="${rest%\"}"
      elif [[ "$rest" == \'*\' ]]; then
        rest="${rest#\'}"
        rest="${rest%\'}"
      fi
      printf '%s' "$rest"
      return 0
    fi
  done < "$file"
}

_file_ota="$(_deploy_get_scalar "$DEPLOY" ota_device)"
_file_cfg="$(_deploy_get_scalar "$DEPLOY" device_yaml)"

CONFIG="${_file_cfg:-reTerminalESPHome.yaml}"

if [[ -n "${OTA_DEVICE:-}" ]]; then
  DEVICE="$OTA_DEVICE"
elif [[ -n "${1:-}" ]]; then
  DEVICE="$1"
else
  DEVICE="$_file_ota"
fi

if [[ -z "$DEVICE" ]]; then
  echo "No OTA target: set ota_device in deploy.local.yaml, or pass hostname/IP as the first argument, or set OTA_DEVICE." >&2
  exit 1
fi

esphome compile "$CONFIG"
exec esphome upload "$CONFIG" --device "$DEVICE"
