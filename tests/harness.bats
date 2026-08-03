load helper

setup() { setup_durj; }

@test "stubs are on PATH and log invocations" {
  run tmux list-sessions
  [ "$status" -eq 0 ]
  grep -q "tmux list-sessions" "$DURJ_STUB_LOG"
}

@test "git stub reports no repo by default" {
  run git rev-parse --show-toplevel
  [ "$status" -eq 128 ]
}
