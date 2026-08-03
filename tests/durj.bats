load helper

setup() {
  setup_durj
  export DURJ_CACHE_TTL=0
}

@test "run attaches to a tmux session named for the tool and scope" {
  export DURJ_STUB_GIT_ROOT=/repo DURJ_TOOL=lazygit
  run bash "$DURJ_ROOT/durj.sh" run
  [ "$status" -eq 0 ]
  grep -q "tmux new-session -A -s hdurj_lazygit_" "$DURJ_STUB_LOG"
}

@test "run uses DURJ_TOOL over state" {
  export DURJ_STUB_GIT_ROOT=/repo DURJ_TOOL=yazi
  printf '{"last_tool":"lazygit","cycle_index":0}' > "$DURJ_STATE_FILE"
  run bash "$DURJ_ROOT/durj.sh" run
  grep -q "hdurj_yazi_" "$DURJ_STUB_LOG"
}

@test "run falls back to state when DURJ_TOOL is absent" {
  export DURJ_STUB_GIT_ROOT=/repo
  unset DURJ_TOOL
  printf '{"last_tool":"yazi","cycle_index":2}' > "$DURJ_STATE_FILE"
  run bash "$DURJ_ROOT/durj.sh" run
  grep -q "hdurj_yazi_" "$DURJ_STUB_LOG"
}

@test "a global-scoped tool starts in PWD, not its scope constant" {
  export DURJ_STUB_GIT_ROOT=/repo DURJ_TOOL=k9s
  run bash "$DURJ_ROOT/durj.sh" run
  [ "$status" -eq 0 ]
  ! grep -q '\-c GLOBAL' "$DURJ_STUB_LOG"
}

@test "toggle with no attached client opens the popup" {
  export DURJ_STUB_GIT_ROOT=/repo DURJ_STUB_TMUX_CLIENTS=""
  run bash "$DURJ_ROOT/durj.sh" toggle
  [ "$status" -eq 0 ]
  grep -q "herdr plugin pane open" "$DURJ_STUB_LOG"
}

@test "toggle passes the tool through --env" {
  export DURJ_STUB_GIT_ROOT=/repo DURJ_STUB_TMUX_CLIENTS=""
  run bash "$DURJ_ROOT/durj.sh" toggle
  grep -q -- "--env DURJ_TOOL=lazygit" "$DURJ_STUB_LOG"
}

@test "toggle with an attached client detaches instead of opening" {
  export DURJ_STUB_GIT_ROOT=/repo DURJ_STUB_TMUX_CLIENTS="/dev/ttys001"
  printf '{"last_tool":"lazygit","cycle_index":0}' > "$DURJ_STATE_FILE"
  run bash "$DURJ_ROOT/durj.sh" toggle
  [ "$status" -eq 0 ]
  grep -q "tmux detach-client" "$DURJ_STUB_LOG"
  ! grep -q "herdr plugin pane open" "$DURJ_STUB_LOG"
}

@test "toggle records the tool it opened" {
  export DURJ_STUB_GIT_ROOT=/repo DURJ_STUB_TMUX_CLIENTS=""
  bash "$DURJ_ROOT/durj.sh" toggle
  source "$DURJ_ROOT/lib/state.sh"
  [ "$(durj_state_get last_tool)" = "lazygit" ]
}

@test "toggle skips an unavailable tool rather than opening it" {
  # Non-git directory: lazygit (index 0) is unavailable, so the drawer must
  # open something else instead of a tool that cannot run.
  unset DURJ_STUB_GIT_ROOT
  export DURJ_STUB_DOCKER_RC=1 DURJ_STUB_TMUX_CLIENTS=""
  printf '{"last_tool":"lazygit","cycle_index":0}' > "$DURJ_STATE_FILE"
  run bash "$DURJ_ROOT/durj.sh" toggle
  [ "$status" -eq 0 ]
  ! grep -q -- "--env DURJ_TOOL=lazygit" "$DURJ_STUB_LOG"
  grep -q -- "--env DURJ_TOOL=yazi" "$DURJ_STUB_LOG"
}

@test "toggle survives set -e when no tool is available at all" {
  # The failure this guards: an unguarded call would kill the script silently,
  # which the user experiences as prefix+d doing nothing.
  unset DURJ_STUB_GIT_ROOT
  export DURJ_STUB_DOCKER_RC=1 DURJ_STUB_TMUX_CLIENTS=""
  cat > "$BATS_TEST_TMPDIR/tools.toml" <<'EOF'
[[tool]]
id = "lazygit"
cmd = ["lazygit"]
scope = "cwd"
requires = "git rev-parse --git-dir"
EOF
  export DURJ_CONFIG_DIR="$BATS_TEST_TMPDIR"
  run bash "$DURJ_ROOT/durj.sh" toggle
  [ "$status" -eq 0 ]
  [[ "$output" == *"no tools available"* ]]
}

@test "cycle detaches the current tool and opens the next" {
  export DURJ_STUB_GIT_ROOT=/repo DURJ_STUB_DOCKER_RC=0
  export DURJ_STUB_TMUX_CLIENTS="/dev/ttys001"
  printf '{"last_tool":"lazygit","cycle_index":0}' > "$DURJ_STATE_FILE"
  run bash "$DURJ_ROOT/durj.sh" cycle
  [ "$status" -eq 0 ]
  grep -q "tmux detach-client" "$DURJ_STUB_LOG"
  grep -q -- "--env DURJ_TOOL=lazydocker" "$DURJ_STUB_LOG"
}

@test "cycle skips unavailable tools" {
  export DURJ_STUB_GIT_ROOT=/repo DURJ_STUB_DOCKER_RC=1
  export DURJ_STUB_TMUX_CLIENTS=""
  printf '{"last_tool":"lazygit","cycle_index":0}' > "$DURJ_STATE_FILE"
  run bash "$DURJ_ROOT/durj.sh" cycle
  [ "$status" -eq 0 ]
  ! grep -q -- "--env DURJ_TOOL=lazydocker" "$DURJ_STUB_LOG"
  grep -q -- "--env DURJ_TOOL=yazi" "$DURJ_STUB_LOG"
}

@test "unknown subcommand fails with usage" {
  run bash "$DURJ_ROOT/durj.sh" bogus
  [ "$status" -eq 2 ]
  [[ "$output" == *usage* ]]
}

@test "no subcommand fails with usage" {
  run bash "$DURJ_ROOT/durj.sh"
  [ "$status" -eq 2 ]
}

@test "the manifest invokes durj.sh by absolute path" {
  # The pane is opened with --cwd set to the USER's directory, so a relative
  # "durj.sh" resolves against that and fails with exit 127 — the popup opens
  # and dies instantly. HERDR_PLUGIN_ROOT is what makes it resolvable.
  run grep -F 'HERDR_PLUGIN_ROOT/durj.sh' "$DURJ_ROOT/herdr-plugin.toml"
  [ "$status" -eq 0 ]
  run grep -E '^command = \["bash", "durj\.sh"' "$DURJ_ROOT/herdr-plugin.toml"
  [ "$status" -ne 0 ]
}

@test "a failed pane open is reported, not swallowed" {
  export DURJ_STUB_GIT_ROOT=/repo DURJ_STUB_TMUX_CLIENTS=""
  export DURJ_STUB_HERDR_OUT='{"error":{"code":"plugin_pane_open_failed","message":"popup already open"}}'
  run bash "$DURJ_ROOT/durj.sh" toggle
  [[ "$output" == *"could not open drawer"* ]]
  [[ "$output" == *"popup already open"* ]]
}

@test "state is not updated when the open fails" {
  # State used to be written before opening, so a failed open left it naming a
  # tool that was never shown — the drawer then reopened onto the wrong one.
  export DURJ_STUB_GIT_ROOT=/repo DURJ_STUB_TMUX_CLIENTS=""
  printf '{"last_tool":"yazi","cycle_index":2}' > "$DURJ_STATE_FILE"
  export DURJ_STUB_HERDR_OUT='{"error":{"code":"plugin_pane_open_failed","message":"nope"}}'
  run bash "$DURJ_ROOT/durj.sh" toggle
  source "$DURJ_ROOT/lib/state.sh"
  [ "$(durj_state_get last_tool)" = "yazi" ]
  [ "$(durj_state_get cycle_index)" = "2" ]
}

@test "concurrent drawer operations coalesce instead of thrashing" {
  # herdr has one popup slot and a detach takes ~400ms to free it. Overlapping
  # invocations lost most presses; a non-blocking lock drops the extras.
  export DURJ_STUB_GIT_ROOT=/repo DURJ_STUB_TMUX_CLIENTS=""
  rm -rf "${TMPDIR:-/tmp}/durj-op.lock"
  bash "$DURJ_ROOT/durj.sh" toggle & bash "$DURJ_ROOT/durj.sh" toggle & wait
  run grep -c "herdr plugin pane open" "$DURJ_STUB_LOG"
  [ "$output" -le 2 ]
  [ ! -d "${TMPDIR:-/tmp}/durj-op.lock" ]
}
