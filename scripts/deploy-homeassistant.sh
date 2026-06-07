#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

DEPLOY="$ROOT/deploy.local.yaml"
DEPLOY_EXAMPLE="$ROOT/deploy.local.yaml.example"
SECRETS="$ROOT/secrets.yaml"
SECRETS_EXAMPLE="$ROOT/secrets.yaml.example"

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
  cat <<'EOF'
Deploy Home Assistant YAML (templates, automations, scripts, helpers) via Samba.

Reads:
  - deploy.local.yaml: ha_samba_host, ha_samba_share, homeassistant_deploy_manifest,
    optional ha_samba_max_protocol, ha_samba_extra_args, ha_api_url, ha_post_deploy_action
  - secrets.yaml: ha_samba_username, ha_samba_password; optional ha_api_token

Manifest (homeassistant/deploy.manifest by default): one line per file:
  local/path|remote/path
Remote paths are under the Samba share (Home Assistant /config). Lines starting with # and blank lines are ignored.

Environment overrides:
  HA_SAMBA_HOST, HA_SAMBA_SHARE, HA_SAMBA_MAX_PROTOCOL, HA_SAMBA_EXTRA_ARGS
  HA_SAMBA_USERNAME, HA_SAMBA_PASSWORD
  HOMEASSISTANT_DEPLOY_MANIFEST
  HA_API_URL, HA_API_TOKEN, HA_POST_DEPLOY_ACTION

ha_post_deploy_action:
  - none
  - yaml_reload  (template, automation, script, reload_core_config — default in example)
  - template_reload
  - restart

Example:
  ./scripts/deploy-homeassistant.sh
EOF
  exit 0
fi

if [[ ! -f "$DEPLOY" ]]; then
  echo "Missing deploy.local.yaml — copy from deploy.local.yaml.example." >&2
  echo "  cp \"$DEPLOY_EXAMPLE\" \"$DEPLOY\"" >&2
  exit 1
fi

if [[ ! -f "$SECRETS" ]]; then
  echo "Missing secrets.yaml — copy from secrets.yaml.example and fill values." >&2
  echo "  cp \"$SECRETS_EXAMPLE\" \"$SECRETS\"" >&2
  exit 1
fi

# Minimal "YAML": one scalar per line, `key: value`. Blank lines and # comments OK.
_get_scalar() {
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

_trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

HOST="${HA_SAMBA_HOST:-$(_get_scalar "$DEPLOY" ha_samba_host)}"
SHARE="${HA_SAMBA_SHARE:-$(_get_scalar "$DEPLOY" ha_samba_share)}"
MANIFEST="${HOMEASSISTANT_DEPLOY_MANIFEST:-$(_get_scalar "$DEPLOY" homeassistant_deploy_manifest)}"
MAX_PROTO="${HA_SAMBA_MAX_PROTOCOL:-$(_get_scalar "$DEPLOY" ha_samba_max_protocol)}"
SMB_EXTRA_ARGS="${HA_SAMBA_EXTRA_ARGS:-$(_get_scalar "$DEPLOY" ha_samba_extra_args)}"

USER="${HA_SAMBA_USERNAME:-$(_get_scalar "$SECRETS" ha_samba_username)}"
PASS="${HA_SAMBA_PASSWORD:-$(_get_scalar "$SECRETS" ha_samba_password)}"
HA_URL="${HA_API_URL:-$(_get_scalar "$DEPLOY" ha_api_url)}"
POST_ACTION="${HA_POST_DEPLOY_ACTION:-$(_get_scalar "$DEPLOY" ha_post_deploy_action)}"
HA_TOKEN="${HA_API_TOKEN:-$(_get_scalar "$SECRETS" ha_api_token)}"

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
  line="$(_trim "$line")"
  [[ -z "$line" ]] && continue
  if [[ "$line" != *"|"* ]]; then
    echo "Invalid manifest line (use: local_path|remote_path): $line" >&2
    exit 1
  fi
  local_rel="$(_trim "${line%%|*}")"
  remote_rel="$(_trim "${line#*|}")"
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
  echo "  $_abs -> //$HOST/$SHARE/$_remote"
  # shellcheck disable=SC2086
  smbclient "//$HOST/$SHARE" -U "${USER}%${PASS}" -m "$MAX_PROTO" ${SMB_EXTRA_ARGS:-} -c "$_cmd"
done

POST_ACTION="${POST_ACTION:-none}"

_post_curl() {
  local path="$1"
  local msg="$2"
  echo "Triggering Home Assistant: $msg"
  curl -fsS \
    -H "Authorization: Bearer ${HA_TOKEN}" \
    -H "Content-Type: application/json" \
    -X POST \
    "${HA_URL%/}/api/services/${path}" >/dev/null
}

if [[ "$POST_ACTION" != "none" ]]; then
  if [[ -z "$HA_URL" ]]; then
    echo "ha_api_url is missing; cannot run post-deploy action '$POST_ACTION'." >&2
    exit 1
  fi
  if [[ -z "$HA_TOKEN" ]]; then
    echo "ha_api_token is missing; cannot run post-deploy action '$POST_ACTION'." >&2
    exit 1
  fi
  if ! command -v curl >/dev/null 2>&1; then
    echo "curl not found; cannot run post-deploy action '$POST_ACTION'." >&2
    exit 1
  fi

  case "$POST_ACTION" in
    yaml_reload)
      _post_curl "template/reload" "template.reload"
      _post_curl "automation/reload" "automation.reload"
      _post_curl "script/reload" "script.reload"
      _post_curl "homeassistant/reload_core_config" "homeassistant.reload_core_config"
      ;;
    template_reload)
      _post_curl "template/reload" "template.reload"
      ;;
    restart)
      echo "Triggering Home Assistant: homeassistant.restart"
      curl -fsS \
        -H "Authorization: Bearer ${HA_TOKEN}" \
        -H "Content-Type: application/json" \
        -X POST \
        "${HA_URL%/}/api/services/homeassistant/restart" >/dev/null
      ;;
    *)
      echo "Unknown ha_post_deploy_action: '$POST_ACTION' (use none|yaml_reload|template_reload|restart)" >&2
      exit 1
      ;;
  esac
fi

echo "Done."
