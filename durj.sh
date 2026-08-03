#!/usr/bin/env bash
#
# Durj — a floating tool drawer for herdr.
#
#   toggle   open the drawer on the last-used tool, or close it if open
#   cycle    advance to the next available tool
#   run      pane entrypoint: attach to (or create) the tool's tmux session
#
# CALLING CONVENTION. This script runs under `set -euo pipefail`, and several
# library functions return non-zero as a NORMAL outcome ("tool unavailable",
# "no tool available"). Every such call must be guarded — as the condition of
# an `if`, or with `|| { ... }`. A bare call, including an unguarded command
# substitution, kills this script SILENTLY: no message, no output, exit 1.
# From the user's side that is a keypress doing nothing at all.

set -euo pipefail

DURJ_ROOT="${DURJ_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
export DURJ_ROOT

source "$DURJ_ROOT/lib/context.sh"
source "$DURJ_ROOT/lib/scope.sh"
source "$DURJ_ROOT/lib/session.sh"
source "$DURJ_ROOT/lib/tools.sh"
source "$DURJ_ROOT/lib/requires.sh"
source "$DURJ_ROOT/lib/state.sh"
source "$DURJ_ROOT/lib/select.sh"

HERDR="${HERDR_BIN_PATH:-herdr}"
PLUGIN_ID="kazbrekker1.durj"

durj_tools() { durj_tools_json "$(durj_tools_file)"; }

durj_tool_field() {
  printf '%s' "$1" | jq -r --argjson n "$2" ".[\$n].$3"
}

# The tmux session backing the tool at index $2.
durj_session_for_index() {
  local tools="$1" idx="$2" id scope_kind scope_path
  id="$(durj_tool_field "$tools" "$idx" id)"
  scope_kind="$(durj_tool_field "$tools" "$idx" scope)"
  scope_path="$(durj_scope_path "$scope_kind" "$(durj_context_cwd)")"
  durj_session_name "$id" "$scope_path"
}

# A session with an attached client is a drawer that is currently visible.
# This replaces pane-id tracking: the spike proved a popup's pane id is
# unobtainable from herdr, and tmux answers the question directly.
durj_is_attached() {
  [ -n "$(tmux list-clients -t "$1" 2>/dev/null)" ]
}

# Detaching makes the popup's `tmux attach` exit, so herdr dismisses the popup
# and restores focus — while the tool keeps running in its session.
durj_detach() {
  tmux detach-client -s "$1" >/dev/null 2>&1 || true
}

# Detach, then wait for the client to actually go.
#
# herdr allows exactly ONE popup session-wide, and the slot is not freed the
# instant detach-client returns — measured at roughly 400ms. Cycling detached
# and reopened faster than that, so the reopen failed with "popup already open"
# and the drawer simply vanished.
durj_detach_and_wait() {
  local session="$1" i
  durj_detach "$session"
  for i in $(seq 1 20); do
    [ -z "$(tmux list-clients -t "$session" 2>/dev/null)" ] && return 0
    sleep 0.1
  done
  return 0
}

durj_open_index() {
  local tools="$1" idx="$2" id
  id="$(durj_tool_field "$tools" "$idx" id)"
  # Do NOT swallow this. herdr allows exactly one popup session-wide, so an
  # open can legitimately fail with "popup already open" — including when
  # Hasr's picker holds the slot. Silently ignoring it made the drawer appear
  # completely dead on a keypress, with nothing logged anywhere.
  local out attempt
  for attempt in $(seq 1 10); do
    out="$("$HERDR" plugin pane open \
      --plugin "$PLUGIN_ID" \
      --entrypoint drawer \
      --placement popup \
      --cwd "$(durj_context_cwd)" \
      --env "DURJ_TOOL=$id" 2>&1)" || true

    if ! printf '%s' "$out" | grep -q '"error"'; then
      # Record only on success. Writing before the open made state describe
      # intent rather than outcome, so a failed open left state naming a tool
      # that was never shown.
      durj_state_set last_tool "$id"
      durj_state_set cycle_index "$idx"
      return 0
    fi

    # Only "popup already open" is worth retrying — the previous popup may
    # still be tearing down. Anything else fails immediately.
    printf '%s' "$out" | grep -q 'popup already open' || break
    sleep 0.15
  done

  if printf '%s' "$out" | grep -q '"error"'; then
    local msg
    msg="$(printf '%s' "$out" | jq -r '.error.message // "unknown"' 2>/dev/null || printf 'unknown')"
    printf 'durj: could not open drawer: %s\n' "$msg" >&2
    return 1
  fi
  return 0
}

# Pane entrypoint. Runs inside the popup.
cmd_run() {
  local tools tool idx scope_kind scope_path session cmd workdir
  tools="$(durj_tools)"
  tool="${DURJ_TOOL:-$(durj_state_get last_tool)}"
  [ -n "$tool" ] || tool="$(durj_tool_field "$tools" 0 id)"

  idx="$(durj_index_of "$tools" "$tool")"
  scope_kind="$(durj_tool_field "$tools" "$idx" scope)"
  scope_path="$(durj_scope_path "$scope_kind" "$(durj_context_cwd)")"
  session="$(durj_session_name "$tool" "$scope_path")"
  cmd="$(printf '%s' "$tools" | jq -r --argjson n "$idx" '.[$n].cmd | join(" ")')"

  # A global-scoped tool has no meaningful directory of its own; start it where
  # the drawer was opened from.
  if [ "$scope_path" = "GLOBAL" ]; then workdir="$(durj_context_cwd)"; else workdir="$scope_path"; fi

  # -A attaches to an existing session or creates one. When the tool exits, the
  # session ends and the popup closes with it.
  exec tmux new-session -A -s "$session" -c "$workdir" "$cmd"
}

cmd_toggle() {
  local tools idx last session id requires
  tools="$(durj_tools)"
  last="$(durj_state_get last_tool)"
  idx="$(durj_index_of "$tools" "$last")"

  session="$(durj_session_for_index "$tools" "$idx")"
  if durj_is_attached "$session"; then
    durj_detach "$session"
    return 0
  fi

  id="$(durj_tool_field "$tools" "$idx" id)"
  requires="$(durj_tool_field "$tools" "$idx" requires)"
  if ! durj_tool_available "$id" "$requires" "$(durj_context_cwd)"; then
    idx="$(durj_next_index "$tools" "$idx" "$(durj_context_cwd)")" || {
      printf 'durj: no tools available here\n' >&2
      return 0
    }
  fi
  durj_open_index "$tools" "$idx"
}

cmd_cycle() {
  local tools idx next session
  tools="$(durj_tools)"
  idx="$(durj_state_get cycle_index)"

  next="$(durj_next_index "$tools" "$idx" "$(durj_context_cwd)")" || {
    printf 'durj: no other tool available\n' >&2
    return 0
  }

  session="$(durj_session_for_index "$tools" "$idx")"
  if durj_is_attached "$session"; then durj_detach_and_wait "$session"; fi

  durj_open_index "$tools" "$next"
}

# One drawer operation at a time, non-blocking.
#
# herdr has a single popup slot and a detach takes ~400ms to free it, so
# overlapping toggles/cycles thrash: measured 8 rapid cycles leaving the drawer
# exactly where it started, with most presses silently lost. A *non-blocking*
# lock coalesces key-repeat into one action — queueing them instead would just
# flicker through several hundred milliseconds of tools nobody asked for.
#
# Stale locks are broken after 10s so a killed process cannot wedge the drawer.
durj_with_lock() {
  local lock="${TMPDIR:-/tmp}/durj-op.lock" stamp now age
  if ! mkdir "$lock" 2>/dev/null; then
    stamp="$(cat "$lock/at" 2>/dev/null || printf 0)"
    now="$(date +%s)"
    case "$stamp" in ''|*[!0-9]*) stamp=0 ;; esac
    age=$(( now - stamp ))
    if [ "$age" -lt 10 ]; then
      return 0          # another operation is in flight; drop this press
    fi
    rm -rf "$lock" 2>/dev/null
    mkdir "$lock" 2>/dev/null || return 0
  fi
  date +%s > "$lock/at" 2>/dev/null
  trap 'rm -rf "${TMPDIR:-/tmp}/durj-op.lock" 2>/dev/null' EXIT INT TERM
  "$@"
}

case "${1:-}" in
  run)    cmd_run ;;
  toggle) durj_with_lock cmd_toggle ;;
  cycle)  durj_with_lock cmd_cycle ;;
  *)      printf 'usage: durj.sh {toggle|cycle|run}\n' >&2; exit 2 ;;
esac
