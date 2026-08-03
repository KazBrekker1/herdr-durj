#!/usr/bin/env bash
# Per-tool availability checks with timeout and short-lived caching.

# NOTE ON CALLING CONVENTION: this returns non-zero to mean "unavailable",
# which is a normal outcome, not an error. Callers run under `set -e`, so every
# call site MUST be guarded — `if durj_tool_available ...; then`, or
# `... || rc=1`. A bare call as a statement terminates the calling script.
# Command substitution counts as unguarded too.

durj_run_with_timeout() {
  local secs="$1" cmd="$2" pid waited=0 limit
  limit=$(( secs * 10 ))
  # Job control puts the background job in its own process group so a timeout
  # can kill the whole group. Killing only $pid leaves the actual command — a
  # grandchild of this shell — running indefinitely; a wedged `docker info`
  # would outlive the drawer and accumulate one stray process per cycle.
  set -m
  ( eval "$cmd" >/dev/null 2>&1 ) &
  pid=$!
  set +m
  while kill -0 "$pid" 2>/dev/null; do
    if [ "$waited" -ge "$limit" ]; then
      kill -9 -"$pid" 2>/dev/null || kill -9 "$pid" 2>/dev/null
      wait "$pid" 2>/dev/null
      return 124
    fi
    sleep 0.1
    waited=$(( waited + 1 ))
  done
  wait "$pid"
}

# durj_tool_available <tool> <check> [cwd]
#
# The check MUST run in the same directory the tool will run in. herdr invokes
# actions with PWD set to the plugin root — which is itself a git repo — so
# running `git rev-parse --git-dir` there passes even when the user is
# somewhere with no repo at all. lazygit then launches in that directory,
# exits instantly, and the popup closes the moment it opens.
#
# The cache is keyed on the directory for the same reason: "lazygit is
# available" is only true relative to a location.
durj_tool_available() {
  local tool="$1" check="$2" cwd="${3:-}"
  [ -z "$check" ] && return 0

  local ttl="${DURJ_CACHE_TTL:-5}"
  local dir="${DURJ_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/durj}"
  local key="$tool"
  if [ -n "$cwd" ]; then
    key="${tool}_$(printf '%s' "$cwd" | { command -v shasum >/dev/null 2>&1 && shasum -a 1 || sha1sum; } | cut -c1-8)"
  fi
  local file="$dir/avail_$key"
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
  local wrapped="$check"
  if [ -n "$cwd" ]; then
    wrapped="cd $(printf '%q' "$cwd") 2>/dev/null && { $check; }"
  fi
  durj_run_with_timeout "${DURJ_REQUIRES_TIMEOUT:-1}" "$wrapped" || rc=1
  printf '%s %s\n' "$now" "$rc" > "$file"
  return "$rc"
}
