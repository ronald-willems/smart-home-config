#!/usr/bin/env bash
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"
cd "$ROOT"
EXAMPLE="$ROOT/deploy.local.yaml.example"

if [[ ! -f "$DEPLOY" ]]; then
  echo "Missing deploy.local.yaml — copy from deploy.local.yaml.example and set ota_device." >&2
  echo "  cp \"$EXAMPLE\" \"$DEPLOY\"" >&2
  exit 1
fi

_file_ota="$(get_scalar "$DEPLOY" ota_device)"
_file_cfg="$(get_scalar "$DEPLOY" device_yaml)"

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
