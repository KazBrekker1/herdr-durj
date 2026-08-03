#!/usr/bin/env bash
# Per-tool availability checks with timeout and short-lived caching.

durj_run_with_timeout() {
  local secs="$1" cmd="$2" pid waited=0 limit
  limit=$(( secs * 10 ))
  ( eval "$cmd" >/dev/null 2>&1 ) &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$waited" -ge "$limit" ]; then
      kill -9 "$pid" 2>/dev/null
      wait "$pid" 2>/dev/null
      return 124
    fi
    sleep 0.1
    waited=$(( waited + 1 ))
  done
  wait "$pid"
}

durj_tool_available() {
  local tool="$1" check="$2"
  [ -z "$check" ] && return 0

  local ttl="${DURJ_CACHE_TTL:-5}"
  local dir="${DURJ_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/durj}"
  local file="$dir/avail_$tool"
  mkdir -p "$dir"

  local now stamp rc
  now="$(date +%s)"

  if [ -f "$file" ]; then
    read -r stamp rc < "$file"
    # Trust the cache only if it is well-formed: two integers, and a timestamp
    # that is not in the future. A partial write would otherwise reach
    # `return "$rc"` with a non-numeric value — and bash returns 0 for that,
    # with no error, silently reporting an unavailable tool as AVAILABLE.
    # That would cycle the drawer into a tool that cannot run.
    if [ -n "$stamp" ] && [ -n "$rc" ] \
       && [ -z "${stamp//[0-9]/}" ] && [ -z "${rc//[0-9]/}" ] \
       && [ "$now" -ge "$stamp" ] && [ $(( now - stamp )) -lt "$ttl" ]; then
      return "$rc"
    fi
  fi

  rc=0
  durj_run_with_timeout "${DURJ_REQUIRES_TIMEOUT:-1}" "$check" || rc=1
  printf '%s %s\n' "$now" "$rc" > "$file"
  return "$rc"
}
