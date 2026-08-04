#!/usr/bin/env bash
#
# Durj — a persistent floating terminal for herdr, one per pane.
#
#   toggle   show the pane's terminal, or hide it if already showing
#   run      pane entrypoint: attach to (or create) that terminal's tmux session
#
# Hiding detaches the tmux client, so the shell keeps running with its history,
# working directory and any job still in flight. Typing `exit` (or Ctrl-D) ends
# the shell, so the next toggle starts a fresh one.
#
# CALLING CONVENTION. This runs under `set -euo pipefail`. Anything that can
# legitimately return non-zero must be guarded — a bare call kills the script
# SILENTLY, which the user experiences as a keypress doing nothing.

set -euo pipefail

DURJ_ROOT="${DURJ_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)}"
export DURJ_ROOT

source "$DURJ_ROOT/lib/context.sh"
source "$DURJ_ROOT/lib/session.sh"

HERDR="${HERDR_BIN_PATH:-herdr}"
PLUGIN_ID="kazbrekker1.durj"

# Tell the user something went wrong.
#
# stderr from a plugin action is captured, but only into `herdr plugin log
# list` — which nobody runs. Verified: a failing action logs
# status=failed exit=3 stderr='...' and surfaces nowhere. A notification is
# the only channel the user actually sees.
durj_notify() {
  printf 'durj: %s\n' "$1" >&2
  "$HERDR" notification show "Durj" --body "$1" --position bottom-right >/dev/null 2>&1 || true
}

# One terminal per pane. DURJ_PANE is injected when the popup is opened; the
# context is only a fallback for direct CLI use.
durj_pane_session() {
  durj_session_name term "${DURJ_PANE:-$(durj_context_pane_id)}"
}

durj_is_attached() {
  [ -n "$(tmux list-clients -t "$1" 2>/dev/null)" ]
}

# Detaching makes the popup's `tmux attach` exit, so herdr dismisses the popup
# and restores focus — while the shell keeps running.
durj_detach() {
  tmux detach-client -s "$1" >/dev/null 2>&1 || true
}

# herdr frees its single popup slot ~400ms after a detach, not immediately.
durj_detach_and_wait() {
  local session="$1" i
  durj_detach "$session"
  for i in $(seq 1 20); do
    [ -z "$(tmux list-clients -t "$session" 2>/dev/null)" ] && return 0
    sleep 0.1
  done
  return 0
}

durj_open() {
  local out attempt pane cwd session
  pane="$(durj_context_pane_id)"
  # Precompute here so the pane does no jq/shasum work before the shell
  # appears. Those three subprocesses cost ~153ms, a third of the visible
  # flicker on open.
  cwd="$(durj_context_cwd)"
  session="$(durj_session_name term "$pane")"
  for attempt in $(seq 1 10); do
    out="$("$HERDR" plugin pane open \
      --plugin "$PLUGIN_ID" \
      --entrypoint drawer \
      --placement popup \
      --cwd "$cwd" \
      --env "DURJ_PANE=$pane" \
      --env "DURJ_SESSION=$session" \
      --env "DURJ_CWD=$cwd" 2>&1)" || true

    printf '%s' "$out" | grep -q '"error"' || return 0

    # herdr allows exactly ONE popup session-wide, so a collision is worth
    # retrying while the previous popup tears down. Anything else fails now.
    printf '%s' "$out" | grep -q 'popup already open' || break
    sleep 0.15
  done

  local msg
  msg="$(printf '%s' "$out" | jq -r '.error.message // "unknown"' 2>/dev/null || printf 'unknown')"
  durj_notify "could not open terminal: $msg"
  return 1
}

# Prepare the session BEFORE any client attaches.
#
# DEFAULT IS INHERIT: Durj sets only what it genuinely needs and leaves the
# status bar, colours and window format to your tmux config. Overriding them
# would wipe out whatever you have configured — Oh my tmux, Catppuccin, a
# hand-rolled bar — for Durj sessions only, which is worse than having no
# styling at all.
#
# DURJ_STATUS:
#   inherit  (default) your tmux config decides how it looks
#   minimal            a plain bar with the cwd and how to exit
#   off                no status bar
#
# Whatever the mode, this runs before attach. The original flicker was the bar
# rendering and then redrawing AFTER a client attached, not the bar existing.
#
# Batched into ONE tmux invocation: each extra invocation is startup cost the
# user sees as a delay before their shell appears.
durj_style() {
  local s="$1" mode="${DURJ_STATUS:-inherit}"

  case "$mode" in
    minimal)
      tmux \
        set-option -t "$s" @durj_pane "${DURJ_PANE:-unknown}" \; \
        set-option -t "$s" destroy-unattached off \; \
        set-option -t "$s" status on \; \
        set-option -t "$s" status-position bottom \; \
        set-option -t "$s" status-justify left \; \
        set-option -t "$s" status-style "bg=default,fg=colour245" \; \
        set-option -t "$s" status-left "#[fg=colour110,bold] durj #[fg=colour240]│#[default] " \; \
        set-option -t "$s" status-left-length 24 \; \
        set-option -t "$s" status-right "#[fg=colour245]#{b:pane_current_path} #[fg=colour240]│ prefix+d hide · exit closes " \; \
        set-option -t "$s" status-right-length 64 \; \
        set-option -t "$s" window-status-format "" \; \
        set-option -t "$s" window-status-current-format "" \
        >/dev/null 2>&1 || true
      ;;
    off)
      tmux \
        set-option -t "$s" @durj_pane "${DURJ_PANE:-unknown}" \; \
        set-option -t "$s" destroy-unattached off \; \
        set-option -t "$s" status off \
        >/dev/null 2>&1 || true
      ;;
    *)
      # inherit — only what Durj needs to function.
      #   @durj_pane        lets `prune` map a session back to its pane
      #   destroy-unattached  hiding must not kill the shell
      tmux \
        set-option -t "$s" @durj_pane "${DURJ_PANE:-unknown}" \; \
        set-option -t "$s" destroy-unattached off \
        >/dev/null 2>&1 || true
      ;;
  esac
  return 0
}

# Pane entrypoint. Runs inside the popup.
cmd_run() {
  local session workdir shell
  # Both are normally injected by durj_open; computing them here is the
  # fallback for direct CLI use, and costs three subprocesses.
  session="${DURJ_SESSION:-$(durj_pane_session)}"
  workdir="${DURJ_CWD:-$(durj_context_cwd)}"
  shell="${DURJ_SHELL:-${SHELL:-/bin/sh}}"

  # Create detached first, then attach, so the status bar can be turned off
  # before anything is drawn. A bar that renders and then redraws is a visible
  # flash, and a single-window scratch terminal has no use for one.
  if ! tmux has-session -t "$session" 2>/dev/null; then
    tmux new-session -d -s "$session" -c "$workdir" "$shell" 2>/dev/null || true
  fi
  durj_style "$session"

  # When the shell exits, the session ends and the popup closes with it.
  exec tmux attach-session -t "$session"
}

cmd_toggle() {
  local session
  session="$(durj_pane_session)"
  if durj_is_attached "$session"; then
    durj_detach_and_wait "$session"
    return 0
  fi
  durj_open || return 0
}

# Reap terminals whose pane no longer exists.
#
# A hidden terminal is a live tmux session, and there is one per pane you have
# ever opened. Close the pane and its terminal keeps running, unreachable —
# they only accumulate. Sessions are matched to panes via the @durj_pane option
# set at creation, because the session name is a one-way hash.
cmd_prune() {
  local live sessions s pane killed=0 kept=0

  if ! live="$("$HERDR" pane list 2>/dev/null | jq -r '.result.panes[].pane_id' 2>/dev/null)"; then
    durj_notify "prune: could not list panes"
    return 0
  fi
  [ -n "$live" ] || { durj_notify "prune: no live panes reported, refusing to reap"; return 0; }

  sessions="$(tmux list-sessions -F '#{session_name}' 2>/dev/null | grep '^hdurj_term_' || true)"
  [ -n "$sessions" ] || { printf 'durj: no terminals to prune\n'; return 0; }

  while IFS= read -r s; do
    [ -n "$s" ] || continue
    pane="$(tmux show-options -t "$s" -v @durj_pane 2>/dev/null || printf '')"
    if [ -n "$pane" ] && printf '%s\n' "$live" | grep -qx "$pane"; then
      printf '  %-24s pane %-8s LIVE  keep\n' "$s" "$pane"
      kept=$(( kept + 1 ))
    else
      printf '  %-24s pane %-8s GONE  killed\n' "$s" "${pane:-?}"
      tmux kill-session -t "$s" >/dev/null 2>&1 || true
      killed=$(( killed + 1 ))
    fi
  done <<< "$sessions"

  printf 'durj: reaped %d, kept %d\n' "$killed" "$kept"
  return 0
}

# One drawer operation at a time, non-blocking.
#
# herdr has a single popup slot and a detach takes ~400ms to free it, so
# overlapping toggles thrash: rapid presses were measured leaving the drawer
# where it started. Dropping extra presses beats queueing them, which would
# only flicker. Stale locks break after 10s so a killed process cannot wedge it.
durj_with_lock() {
  local lock="${TMPDIR:-/tmp}/durj-op.lock" stamp now age
  if ! mkdir "$lock" 2>/dev/null; then
    stamp="$(cat "$lock/at" 2>/dev/null || printf 0)"
    now="$(date +%s)"
    case "$stamp" in ''|*[!0-9]*) stamp=0 ;; esac
    age=$(( now - stamp ))
    if [ "$age" -lt 10 ]; then
      return 0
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
  prune)  cmd_prune ;;
  *)      printf 'usage: durj.sh {toggle|run|prune}\n' >&2; exit 2 ;;
esac
