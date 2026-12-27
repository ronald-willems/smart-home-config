#!/usr/bin/env bash
# Deploy Home Assistant YAML (configuration, templates, automations, scripts, helpers) via Samba.
#
# Usage:
#   ./scripts/deploy-homeassistant.sh           upload the manifest files, verify them, run the post-deploy action
#   ./scripts/deploy-homeassistant.sh --diff    only compare: show what a deploy would change (- server, + repo).
#                                               Uploads nothing. Exit code 1 if there are differences.
#   ./scripts/deploy-homeassistant.sh -h        show this help
#
# Reads:
#   - deploy.local.yaml: ha_samba_host, ha_samba_share, homeassistant_deploy_manifest,
#     optional ha_samba_max_protocol, ha_samba_extra_args, ha_api_url, ha_post_deploy_action
#   - secrets.yaml: ha_samba_username, ha_samba_password; optional ha_api_token
#
# Manifest (homeassistant/deploy.manifest by default): one line per file:
#   local/path|remote/path
# Remote paths are under the Samba share (Home Assistant /config). Lines starting with # and blank lines are ignored.
#
# Environment overrides:
#   HA_SAMBA_HOST, HA_SAMBA_SHARE, HA_SAMBA_MAX_PROTOCOL, HA_SAMBA_EXTRA_ARGS
#   HA_SAMBA_USERNAME, HA_SAMBA_PASSWORD
#   HOMEASSISTANT_DEPLOY_MANIFEST
#   HA_API_URL, HA_API_TOKEN, HA_POST_DEPLOY_ACTION
#
# ha_post_deploy_action:
#   - none
#   - yaml_reload      groups, input_* helpers, template, automation, script, core config (default in example)
#   - template_reload
#   - restart          config check, restart, wait until Home Assistant is back
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/lib/common.sh"
cd "$ROOT"

MODE=deploy
case "${1:-}" in
  "") ;;
  -h|--help) show_help "$0"; exit 0 ;;
  --diff) MODE=diff ;;
  *) echo "Unknown option: $1 (see --help)" >&2; exit 1 ;;
esac

for _file in "$DEPLOY" "$SECRETS"; do
  if [[ ! -f "$_file" ]]; then
    echo "Missing $(basename "$_file"). Copy it from the example and fill in the values:" >&2
    echo "  cp \"$_file.example\" \"$_file\"" >&2
    exit 1
  fi
done

HOST="${HA_SAMBA_HOST:-$(get_scalar "$DEPLOY" ha_samba_host)}"
SHARE="${HA_SAMBA_SHARE:-$(get_scalar "$DEPLOY" ha_samba_share)}"
MANIFEST="${HOMEASSISTANT_DEPLOY_MANIFEST:-$(get_scalar "$DEPLOY" homeassistant_deploy_manifest)}"
MAX_PROTO="${HA_SAMBA_MAX_PROTOCOL:-$(get_scalar "$DEPLOY" ha_samba_max_protocol)}"
SMB_EXTRA_ARGS="${HA_SAMBA_EXTRA_ARGS:-$(get_scalar "$DEPLOY" ha_samba_extra_args)}"
POST_ACTION="${HA_POST_DEPLOY_ACTION:-$(get_scalar "$DEPLOY" ha_post_deploy_action)}"

USER="${HA_SAMBA_USERNAME:-$(get_scalar "$SECRETS" ha_samba_username)}"
PASS="${HA_SAMBA_PASSWORD:-$(get_scalar "$SECRETS" ha_samba_password)}"

if [[ -z "$HOST" || -z "$SHARE" ]]; then
  echo "Missing HA Samba config. Set ha_samba_host and ha_samba_share in deploy.local.yaml (or env)." >&2
  exit 1
fi

MANIFEST="${MANIFEST:-homeassistant/deploy.manifest}"
if [[ "$MANIFEST" != /* ]]; then
  MANIFEST="$ROOT/$MANIFEST"
fi

if [[ ! -f "$MANIFEST" ]]; then
  echo "Deploy manifest not found: $MANIFEST" >&2
  echo "Set homeassistant_deploy_manifest in deploy.local.yaml or HOMEASSISTANT_DEPLOY_MANIFEST." >&2
  exit 1
fi

if [[ -z "$USER" || -z "$PASS" ]]; then
  echo "Missing HA Samba credentials. Set ha_samba_username and ha_samba_password in secrets.yaml (or env)." >&2
  exit 1
fi

if ! command -v smbclient >/dev/null 2>&1; then
  echo "smbclient not found. Install it, then retry." >&2
  echo "  macOS (Homebrew): brew install samba" >&2
  exit 1
fi

# Build smbclient mkdir chain for a remote path's parent directories (under share root).
_mkdir_chain_for_path() {
  local remote_path="$1"
  local _remote_dir
  _remote_dir="$(dirname "$remote_path")"
  [[ "$_remote_dir" == "." ]] && return 0
  local _acc="" _mkdir_cmds="" p
  IFS='/' read -r -a _parts <<< "$_remote_dir"
  for p in "${_parts[@]}"; do
    [[ -z "$p" ]] && continue
    if [[ -z "$_acc" ]]; then
      _acc="$p"
    else
      _acc="$_acc/$p"
    fi
    _mkdir_cmds+="mkdir \"$_acc\"; "
  done
  printf '%s' "$_mkdir_cmds"
}

# --- Parse manifest: collect (local_abs, remote_rel) pairs ---
_pairs=()
while IFS= read -r line || [[ -n "$line" ]]; do
  line="${line%%#*}"
  line="$(trim "$line")"
  [[ -z "$line" ]] && continue
  if [[ "$line" != *"|"* ]]; then
    echo "Invalid manifest line (use: local_path|remote_path): $line" >&2
    exit 1
  fi
  local_rel="$(trim "${line%%|*}")"
  remote_rel="$(trim "${line#*|}")"
  if [[ -z "$local_rel" || -z "$remote_rel" ]]; then
    echo "Invalid manifest line (empty path): $line" >&2
    exit 1
  fi
  local_abs="$ROOT/$local_rel"
  if [[ ! -f "$local_abs" ]]; then
    echo "Local file not found: $local_abs" >&2
    exit 1
  fi
  _pairs+=("${local_abs}"$'\t'"${remote_rel}")
done < "$MANIFEST"

if [[ ${#_pairs[@]} -eq 0 ]]; then
  echo "Manifest has no file entries: $MANIFEST" >&2
  exit 1
fi

# Homebrew samba may not ship an smb.conf by default; avoid a noisy warning.
if [[ -z "${SMB_CONF_PATH:-}" ]]; then
  if [[ -f "/opt/homebrew/etc/smb.conf" ]]; then
    export SMB_CONF_PATH="/opt/homebrew/etc/smb.conf"
  else
    export SMB_CONF_PATH="/dev/null"
  fi
fi

MAX_PROTO="${MAX_PROTO:-SMB3}"

if [[ "$HOST" == *.local ]]; then
  echo "Note: '$HOST' is an mDNS hostname. If SMB negotiation fails, try setting ha_samba_host to your Home Assistant IP." >&2
fi

# Run smbclient commands. -E sends its messages to stderr, so stdout only holds file contents.
_smb() {
  # shellcheck disable=SC2086
  smbclient -E "//$HOST/$SHARE" -U "${USER}%${PASS}" -m "$MAX_PROTO" ${SMB_EXTRA_ARGS:-} -c "$1"
}

# Upload without the harmless "directory already exists" noise; other messages still show.
_upload() {
  local out rc=0
  out="$(_smb "$1" 2>&1)" || rc=$?
  printf '%s\n' "$out" \
    | grep -vE '^(NT_STATUS_OBJECT_NAME_COLLISION making remote directory|putting file|[[:space:]]*$)' >&2 || true
  return "$rc"
}

# Compare every manifest file on the server with the repo. Returns 1 if anything differs or can't be read.
_compare() {
  local pair abs remote server rc=0
  for pair in "${_pairs[@]}"; do
    IFS=$'\t' read -r abs remote <<< "$pair"
    # The trailing "x" keeps newlines at the end of the file, which $(...) would strip.
    if ! server="$(_smb "get \"$remote\" -" 2>/dev/null && printf x)"; then
      echo "Not on the server (or not readable): $remote"
      rc=1
      continue
    fi
    if ! printf '%s' "${server%x}" | diff -u -L "server/$remote" -L "repo/${abs#"$ROOT"/}" - "$abs"; then
      rc=1
    fi
  done
  return "$rc"
}

if [[ "$MODE" == "diff" ]]; then
  _compare || exit 1
  echo "No differences: the server matches the repo (${#_pairs[@]} files)."
  exit 0
fi

echo "Uploading via Samba..."
for _pair in "${_pairs[@]}"; do
  IFS=$'\t' read -r _abs _remote <<< "$_pair"
  _remote_dir="$(dirname "$_remote")"
  _remote_file="$(basename "$_remote")"
  _mkdir_cmds="$(_mkdir_chain_for_path "$_remote")"
  if [[ "$_remote_dir" == "." ]]; then
    _cmd="${_mkdir_cmds}put \"$_abs\" \"$_remote_file\""
  else
    _cmd="${_mkdir_cmds}cd \"$_remote_dir\"; put \"$_abs\" \"$_remote_file\""
  fi
  echo "  ${_abs#"$ROOT"/} -> $_remote"
  _upload "$_cmd" || { echo "Upload failed: $_remote. Nothing was reloaded." >&2; exit 1; }
done

if ! _compare; then
  echo "Verification failed: the server does not match the repo. Nothing was reloaded." >&2
  exit 1
fi
echo "Verified: ${#_pairs[@]} files on the server match the repo."

_reload() {
  echo "Triggering Home Assistant: ${1/\//.}"
  ha_api POST "/api/services/$1" '{}' >/dev/null
}

case "${POST_ACTION:-none}" in
  none) ;;
  yaml_reload)
    ha_init
    # Groups and helpers first, because templates and automations use them. They may not all be in use,
    # so a failure here is reported but does not stop the deploy.
    for _domain in group input_boolean input_number input_datetime; do
      _reload "$_domain/reload" || echo "  $_domain.reload failed (is $_domain in configuration.yaml?)" >&2
    done
    _reload template/reload
    _reload automation/reload
    _reload script/reload
    _reload homeassistant/reload_core_config
    ;;
  template_reload)
    ha_init
    _reload template/reload
    ;;
  restart)
    "$ROOT/scripts/ha-restart.sh"
    ;;
  *)
    echo "Unknown ha_post_deploy_action: '$POST_ACTION' (use none|yaml_reload|template_reload|restart)" >&2
    exit 1
    ;;
esac

echo "Done."
