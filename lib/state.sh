#!/usr/bin/env bash
# state.json: last_tool, cycle_index.
#
# Note: durj_state_set writes every value as a JSON string, so cycle_index is
# stored as "2" rather than 2. Reads go through `tostring` and all arithmetic
# happens in bash, so this is harmless — but do not write jq expressions that
# assume a numeric type (e.g. `.cycle_index + 1`).

# DURJ_STATE_FILE is a test override. herdr supplies a per-plugin state dir;
# fall back to XDG for direct CLI use.
durj_state_file() {
  if [ -n "${DURJ_STATE_FILE:-}" ]; then
    printf '%s' "$DURJ_STATE_FILE"
  elif [ -n "${HERDR_PLUGIN_STATE_DIR:-}" ]; then
    printf '%s' "$HERDR_PLUGIN_STATE_DIR/state.json"
  else
    printf '%s' "${XDG_STATE_HOME:-$HOME/.local/state}/durj/state.json"
  fi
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

# Read-modify-write, serialised.
#
# `mv` is atomic, so a reader never sees a torn file — but atomicity of the
# rename says nothing about the read-then-compute-then-rename sequence, which
# is a classic lost update. Measured at 24/25 pairs lost without a lock, using
# separate processes. It is reachable in normal use: a toggle can hold state
# open for up to a second while a `requires` check times out, and any keypress
# in that window races it.
#
# mkdir is the lock primitive because it is atomic on every POSIX filesystem
# and needs no flock(1), which macOS does not ship.
durj_state_set() {
  local key="$1" value="$2" f tmp lock waited=0
  f="$(durj_state_file)"
  mkdir -p "$(dirname "$f")"
  lock="$f.lock"

  while ! mkdir "$lock" 2>/dev/null; do
    waited=$(( waited + 1 ))
    if [ "$waited" -ge 30 ]; then
      # Holder died without releasing. Break it rather than hang a keypress.
      rm -rf "$lock" 2>/dev/null
      mkdir "$lock" 2>/dev/null
      break
    fi
    sleep 0.1
  done

  # $$ alone is not unique: in a background subshell it is the parent's PID.
  tmp="$f.tmp.$$.$RANDOM"
  if durj_state_read | jq --arg k "$key" --arg v "$value" '.[$k] = $v' > "$tmp"; then
    mv "$tmp" "$f"
  fi
  rm -f "$tmp" 2>/dev/null
  rmdir "$lock" 2>/dev/null

  # Explicit success. Without this the function's status is rmdir's, which
  # fails if another process already broke a stale lock — and callers run
  # under `set -e`, so a failed cleanup would kill the drawer on a keypress.
  return 0
}
