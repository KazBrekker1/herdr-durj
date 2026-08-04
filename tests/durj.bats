load helper

setup() { setup_durj; }

@test "run creates then attaches a session keyed on the pane" {
  export DURJ_PANE="wZ:p1"
  run bash "$DURJ_ROOT/durj.sh" run
  [ "$status" -eq 0 ]
  grep -q "tmux new-session -d -s hdurj_term_" "$DURJ_STUB_LOG"
  grep -q "tmux attach-session -t hdurj_term_" "$DURJ_STUB_LOG"
}

@test "run attaches without recreating when the session already exists" {
  export DURJ_PANE="wZ:p1" DURJ_STUB_TMUX_HAS=1
  run bash "$DURJ_ROOT/durj.sh" run
  [ "$status" -eq 0 ]
  ! grep -q "tmux new-session" "$DURJ_STUB_LOG"
  grep -q "tmux attach-session" "$DURJ_STUB_LOG"
}

@test "by default the user's tmux config is left alone" {
  # Overriding status-left/right/style for Durj sessions would wipe out
  # whatever the user has configured (Oh my tmux, Catppuccin, ...) — worse
  # than no styling at all.
  export DURJ_PANE="wZ:p1"
  run bash "$DURJ_ROOT/durj.sh" run
  ! grep -q "status-left" "$DURJ_STUB_LOG"
  ! grep -q "status-right" "$DURJ_STUB_LOG"
  ! grep -q "status-style" "$DURJ_STUB_LOG"
  ! grep -q "window-status-format" "$DURJ_STUB_LOG"
}

@test "inherit mode still sets what Durj needs to function" {
  export DURJ_PANE="wZ:p1"
  run bash "$DURJ_ROOT/durj.sh" run
  grep -q -- "@durj_pane wZ:p1" "$DURJ_STUB_LOG"
  grep -q "destroy-unattached off" "$DURJ_STUB_LOG"
}

@test "session prep happens before attaching" {
  # The flicker was tmux redrawing AFTER a client attached.
  export DURJ_PANE="wZ:p1"
  run bash "$DURJ_ROOT/durj.sh" run
  style_line=$(grep -n "set-option" "$DURJ_STUB_LOG" | head -1 | cut -d: -f1)
  attach_line=$(grep -n "attach-session" "$DURJ_STUB_LOG" | head -1 | cut -d: -f1)
  [ "$style_line" -lt "$attach_line" ]
}

@test "DURJ_STATUS=minimal opts in to Durj's own bar" {
  export DURJ_PANE="wZ:p1" DURJ_STATUS=minimal
  run bash "$DURJ_ROOT/durj.sh" run
  grep -q "status-left" "$DURJ_STUB_LOG"
  grep -q "prefix+d hide" "$DURJ_STUB_LOG"
}

@test "styling is one tmux call, not a dozen" {
  # Twelve separate set-option calls would put back the startup cost that
  # precomputing DURJ_SESSION/DURJ_CWD just removed.
  export DURJ_PANE="wZ:p1"
  run bash "$DURJ_ROOT/durj.sh" run
  n=$(grep -c "^tmux set-option" "$DURJ_STUB_LOG")
  [ "$n" -le 1 ]
}

@test "DURJ_STATUS=off gives a bare shell but still tags the session" {
  export DURJ_PANE="wZ:p1" DURJ_STATUS=off
  run bash "$DURJ_ROOT/durj.sh" run
  grep -q "status off" "$DURJ_STUB_LOG"
  grep -q -- "@durj_pane wZ:p1" "$DURJ_STUB_LOG"
}

@test "run uses the injected session and cwd without recomputing" {
  # durj_open precomputes these so the pane does no jq/shasum work before the
  # shell appears — roughly a third of the visible flicker.
  export DURJ_SESSION=hdurj_term_deadbeef DURJ_CWD=/tmp
  run bash "$DURJ_ROOT/durj.sh" run
  grep -q "hdurj_term_deadbeef" "$DURJ_STUB_LOG"
  grep -q -- "-c /tmp" "$DURJ_STUB_LOG"
}

@test "different panes get different sessions" {
  DURJ_PANE="wZ:p1" bash "$DURJ_ROOT/durj.sh" run
  a=$(grep -o "hdurj_term_[a-f0-9]*" "$DURJ_STUB_LOG" | head -1)
  : > "$DURJ_STUB_LOG"
  DURJ_PANE="wZ:p2" bash "$DURJ_ROOT/durj.sh" run
  b=$(grep -o "hdurj_term_[a-f0-9]*" "$DURJ_STUB_LOG" | head -1)
  [ -n "$a" ] && [ -n "$b" ] && [ "$a" != "$b" ]
}

@test "the same pane always gets the same session" {
  DURJ_PANE="wZ:p1" bash "$DURJ_ROOT/durj.sh" run
  a=$(grep -o "hdurj_term_[a-f0-9]*" "$DURJ_STUB_LOG" | head -1)
  : > "$DURJ_STUB_LOG"
  DURJ_PANE="wZ:p1" bash "$DURJ_ROOT/durj.sh" run
  b=$(grep -o "hdurj_term_[a-f0-9]*" "$DURJ_STUB_LOG" | head -1)
  [ "$a" = "$b" ]
}

@test "run starts a shell, not a fixed tool" {
  export DURJ_PANE="wZ:p1" DURJ_SHELL=/bin/zsh
  run bash "$DURJ_ROOT/durj.sh" run
  grep -q "new-session -d .* /bin/zsh" "$DURJ_STUB_LOG"
}

@test "toggle opens when nothing is attached" {
  export DURJ_STUB_TMUX_CLIENTS=""
  run bash "$DURJ_ROOT/durj.sh" toggle
  [ "$status" -eq 0 ]
  grep -q "herdr plugin pane open" "$DURJ_STUB_LOG"
}

@test "toggle passes the pane id, session and cwd through --env" {
  export DURJ_STUB_TMUX_CLIENTS=""
  export HERDR_PLUGIN_CONTEXT_JSON='{"focused_pane_id":"wK:p7"}'
  run bash "$DURJ_ROOT/durj.sh" toggle
  grep -q -- "--env DURJ_PANE=wK:p7" "$DURJ_STUB_LOG"
  grep -q -- "--env DURJ_SESSION=hdurj_term_" "$DURJ_STUB_LOG"
  grep -q -- "--env DURJ_CWD=" "$DURJ_STUB_LOG"
}

@test "toggle hides (detaches) when already showing" {
  export DURJ_STUB_TMUX_CLIENTS="/dev/ttys001"
  run bash "$DURJ_ROOT/durj.sh" toggle
  [ "$status" -eq 0 ]
  grep -q "tmux detach-client" "$DURJ_STUB_LOG"
  ! grep -q "herdr plugin pane open" "$DURJ_STUB_LOG"
}

@test "a failed open is reported, not swallowed" {
  export DURJ_STUB_TMUX_CLIENTS=""
  export DURJ_STUB_HERDR_OUT='{"error":{"code":"plugin_pane_open_failed","message":"popup already open"}}'
  run bash "$DURJ_ROOT/durj.sh" toggle
  [[ "$output" == *"could not open terminal"* ]]
  [[ "$output" == *"popup already open"* ]]
}

@test "a failed open does not kill the caller under set -e" {
  export DURJ_STUB_TMUX_CLIENTS=""
  export DURJ_STUB_HERDR_OUT='{"error":{"message":"nope"}}'
  run bash "$DURJ_ROOT/durj.sh" toggle
  [ "$status" -eq 0 ]
}

@test "concurrent toggles coalesce and leave no lock behind" {
  export DURJ_STUB_TMUX_CLIENTS=""
  rm -rf "${TMPDIR:-/tmp}/durj-op.lock"
  bash "$DURJ_ROOT/durj.sh" toggle & bash "$DURJ_ROOT/durj.sh" toggle & wait
  [ ! -d "${TMPDIR:-/tmp}/durj-op.lock" ]
}

@test "the manifest invokes durj.sh by absolute path" {
  run grep -F 'HERDR_PLUGIN_ROOT/durj.sh' "$DURJ_ROOT/herdr-plugin.toml"
  [ "$status" -eq 0 ]
  run grep -E '^command = \["bash", "durj\.sh"' "$DURJ_ROOT/herdr-plugin.toml"
  [ "$status" -ne 0 ]
}

@test "unknown subcommand fails with usage" {
  run bash "$DURJ_ROOT/durj.sh" bogus
  [ "$status" -eq 2 ]
  [[ "$output" == *usage* ]]
}

@test "the session is tagged with its pane id for prune" {
  # The session name is a one-way hash, so prune cannot map back without this.
  export DURJ_PANE="wZ:p1"
  run bash "$DURJ_ROOT/durj.sh" run
  grep -q -- "@durj_pane wZ:p1" "$DURJ_STUB_LOG"
}

@test "prune refuses to reap when no live panes are reported" {
  # A failure to list panes must not be read as "every pane is gone".
  export DURJ_STUB_HERDR_OUT='{"result":{"panes":[]}}'
  run bash "$DURJ_ROOT/durj.sh" prune
  [ "$status" -eq 0 ]
  ! grep -q "kill-session" "$DURJ_STUB_LOG"
}

@test "prune keeps a terminal whose pane is still live" {
  export DURJ_STUB_HERDR_OUT='{"result":{"panes":[{"pane_id":"wZ:p1"}]}}'
  export DURJ_STUB_TMUX_SESSIONS="hdurj_term_aaaa"
  run bash "$DURJ_ROOT/durj.sh" prune
  [ "$status" -eq 0 ]
}
