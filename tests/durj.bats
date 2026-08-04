load helper

setup() { setup_durj; }

@test "run attaches to a tmux session keyed on the pane" {
  export DURJ_PANE="wZ:p1"
  run bash "$DURJ_ROOT/durj.sh" run
  [ "$status" -eq 0 ]
  grep -q "tmux new-session -A -s hdurj_term_" "$DURJ_STUB_LOG"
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
  grep -q "/bin/zsh" "$DURJ_STUB_LOG"
}

@test "toggle opens when nothing is attached" {
  export DURJ_STUB_TMUX_CLIENTS=""
  run bash "$DURJ_ROOT/durj.sh" toggle
  [ "$status" -eq 0 ]
  grep -q "herdr plugin pane open" "$DURJ_STUB_LOG"
}

@test "toggle passes the pane id through --env" {
  export DURJ_STUB_TMUX_CLIENTS=""
  export HERDR_PLUGIN_CONTEXT_JSON='{"focused_pane_id":"wK:p7"}'
  run bash "$DURJ_ROOT/durj.sh" toggle
  grep -q -- "--env DURJ_PANE=wK:p7" "$DURJ_STUB_LOG"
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
