#!/usr/bin/env bash
# Tool selection: index lookup and cycling with availability skipping.
#
# CALLING CONVENTION: durj_next_index and durj_first_available_index return
# non-zero when no tool is available. That is a normal outcome. Callers run
# under `set -e`, so every call site must be guarded —
# `next="$(durj_next_index ...)" || { ...handle... }`. A bare or
# unguarded-substitution call kills the calling script silently.

durj_index_of() {
  local tools_json="$1" want="$2" idx
  idx="$(printf '%s' "$tools_json" | jq --arg id "$want" 'map(.id) | index($id) // 0')"
  printf '%s' "$idx"
}

# Advance from $2, skipping unavailable tools. Returns 1 if none are available.
durj_next_index() {
  local tools_json="$1" from="$2" cwd="${3:-}" count i candidate id requires
  count="$(printf '%s' "$tools_json" | jq 'length')"
  [ "$count" -eq 0 ] && return 1

  for (( i = 1; i <= count; i++ )); do
    candidate=$(( (from + i) % count ))
    id="$(printf '%s' "$tools_json" | jq -r --argjson n "$candidate" '.[$n].id')"
    requires="$(printf '%s' "$tools_json" | jq -r --argjson n "$candidate" '.[$n].requires')"
    if durj_tool_available "$id" "$requires" "$cwd"; then
      printf '%s' "$candidate"
      return 0
    fi
  done
  return 1
}

# First available tool at or after index 0. Returns 1 if none.
durj_first_available_index() {
  local tools_json="$1" cwd="${2:-}"
  durj_next_index "$tools_json" "$(( $(printf '%s' "$tools_json" | jq 'length') - 1 ))" "$cwd"
}
