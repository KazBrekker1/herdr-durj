#!/usr/bin/env bash
# Load tools.toml as a normalised JSON array.

durj_tools_json() {
  local file="$1"
  [ -f "$file" ] || return 1
  yq -p toml -o json '[.tool[] | {
    "id": .id,
    "cmd": .cmd,
    "scope": (.scope // "cwd"),
    "requires": (.requires // "")
  }]' "$file"
}

# Resolve which config file wins: user config dir, else shipped defaults.
durj_tools_file() {
  local user="${DURJ_CONFIG_DIR:-}/tools.toml"
  if [ -n "${DURJ_CONFIG_DIR:-}" ] && [ -f "$user" ]; then
    printf '%s' "$user"
  else
    printf '%s' "${DURJ_ROOT}/config/tools.toml"
  fi
}
