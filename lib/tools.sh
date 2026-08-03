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
#
# herdr supplies HERDR_PLUGIN_CONFIG_DIR; DURJ_CONFIG_DIR is a test override and
# takes precedence. An earlier version read only DURJ_CONFIG_DIR, which herdr
# never sets — so the user-config path was unreachable in production and every
# user silently got the shipped defaults.
durj_tools_file() {
  local dir="${DURJ_CONFIG_DIR:-${HERDR_PLUGIN_CONFIG_DIR:-}}"
  local user="${dir}/tools.toml"
  if [ -n "$dir" ] && [ -f "$user" ]; then
    printf '%s' "$user"
  else
    printf '%s' "${DURJ_ROOT}/config/tools.toml"
  fi
}
