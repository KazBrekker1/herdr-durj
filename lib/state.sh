#!/usr/bin/env bash
# state.json: last_tool, cycle_index.
#
# Note: durj_state_set writes every value as a JSON string, so cycle_index is
# stored as "2" rather than 2. Reads go through `tostring` and all arithmetic
# happens in bash, so this is harmless — but do not write jq expressions that
# assume a numeric type (e.g. `.cycle_index + 1`).

durj_state_file() {
  printf '%s' "${DURJ_STATE_FILE:-${XDG_STATE_HOME:-$HOME/.local/state}/durj/state.json}"
}

durj_state_read() {
  local f; f="$(durj_state_file)"
  if [ -f "$f" ] && jq -e . "$f" >/dev/null 2>&1; then
    cat "$f"
  else
    printf '{"last_tool":"","cycle_index":0}'
  fi
}

durj_state_get() {
  durj_state_read | jq -r --arg k "$1" '.[$k] // "" | tostring'
}

durj_state_set() {
  local key="$1" value="$2" f tmp
  f="$(durj_state_file)"
  mkdir -p "$(dirname "$f")"
  tmp="$f.tmp.$$"
  durj_state_read | jq --arg k "$key" --arg v "$value" '.[$k] = $v' > "$tmp"
  mv "$tmp" "$f"
}
