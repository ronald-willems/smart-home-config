# Shared helpers for scripts/*.sh. Source this file, do not run it.
# Secrets are read here and never printed; keep it that way (no `set -x`, no echo of HA_TOKEN).

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DEPLOY="$ROOT/deploy.local.yaml"
SECRETS="$ROOT/secrets.yaml"

# Print the comment block at the top of a script (from line 2 to the first non-comment line).
show_help() {
  awk 'NR > 1 { if (!/^#/) exit; sub(/^# ?/, ""); print }' "$1"
}

trim() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

# Minimal "YAML": one scalar per line, `key: value`. Blank lines and # comments OK. No lists or multiline values.
get_scalar() {
  local file="$1" key="$2" line rest
  [[ -f "$file" ]] || return 0
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ "$line" =~ ^[[:space:]]*# ]] && continue
    if [[ "$line" =~ ^[[:space:]]*${key}:[[:space:]]*(.*)$ ]]; then
      rest="${BASH_REMATCH[1]}"
      rest="${rest//$'\r'/}"
      rest="$(trim "${rest%%#*}")"
      if [[ "$rest" == \"*\" ]]; then
        rest="${rest#\"}"; rest="${rest%\"}"
      elif [[ "$rest" == \'*\' ]]; then
        rest="${rest#\'}"; rest="${rest%\'}"
      fi
      printf '%s' "$rest"
      return 0
    fi
  done < "$file"
}

# Set HA_URL and HA_TOKEN (environment overrides: HA_API_URL, HA_API_TOKEN).
ha_init() {
  HA_URL="${HA_API_URL:-$(get_scalar "$DEPLOY" ha_api_url)}"
  HA_URL="${HA_URL:-http://homeassistant.local:8123}"
  HA_URL="${HA_URL%/}"
  HA_TOKEN="${HA_API_TOKEN:-$(get_scalar "$SECRETS" ha_api_token)}"
  if [[ -z "$HA_TOKEN" ]]; then
    echo "ha_api_token missing: copy secrets.yaml.example to secrets.yaml and fill it in." >&2
    return 1
  fi
}

# ha_api METHOD PATH [JSON]: print the response body. On an HTTP error, print Home Assistant's own
# message to stderr and return 22. On a connection error, return curl's exit code.
# The token goes through a file descriptor so it does not show up in the process list.
ha_api() {
  local method="$1" path="$2" data="${3:-}" out code rc=0
  local args=(-sS --max-time "${HA_TIMEOUT:-60}" -X "$method" -w $'\n%{http_code}')
  [[ -n "$data" ]] && args+=(-H "Content-Type: application/json" --data-binary "$data")
  out="$(curl "${args[@]}" -H @<(printf 'Authorization: Bearer %s\n' "$HA_TOKEN") "${HA_URL}${path}")" || rc=$?
  [[ $rc -ne 0 ]] && return "$rc"
  code="${out##*$'\n'}"
  out="${out%$'\n'*}"
  if [[ "$code" != 2* ]]; then
    echo "Home Assistant returned HTTP $code for $method ${path%%\?*}: ${out:-(no message)}" >&2
    return 22
  fi
  printf '%s\n' "$out"
}

# Best-effort masking of credentials and email addresses in text that may end up in an agent's context.
redact() {
  sed -E \
    -e 's/[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}/<email>/g' \
    -e 's/eyJ[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)?/<token>/g' \
    -e 's/([Bb][Ee][Aa][Rr][Ee][Rr] )[^ "'"'"',]+/\1<redacted>/g' \
    -e 's/(([Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|[Pp][Aa][Ss][Ss][Ww][Dd]|[Tt][Oo][Kk][Ee][Nn]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Aa][Pp][Ii]_?[Kk][Ee][Yy]|[Ll][Oo][Cc][Aa][Ll]_?[Kk][Ee][Yy])[A-Za-z_]*["'"'"']?[ ]*[:=][ ]*)["'"'"']?[^ "'"'"',}&]+["'"'"']?/\1<redacted>/g'
}
