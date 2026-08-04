load helper

setup() { setup_durj; }

@test "stubs are on PATH and log invocations" {
  run tmux list-sessions
  [ "$status" -eq 0 ]
  grep -q "tmux list-sessions" "$DURJ_STUB_LOG"
}

@test "tmux stub reports no session by default so the create path runs" {
  run tmux has-session -t whatever
  [ "$status" -ne 0 ]
}
