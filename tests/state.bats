load helper

setup() { setup_durj; source "$DURJ_ROOT/lib/state.sh"; }

@test "reading absent state yields defaults" {
  [ "$(durj_state_get last_tool)" = "" ]
  [ "$(durj_state_get cycle_index)" = "0" ]
}

@test "set then get round-trips" {
  durj_state_set last_tool lazygit
  [ "$(durj_state_get last_tool)" = "lazygit" ]
}

@test "setting one key preserves the others" {
  durj_state_set last_tool yazi
  durj_state_set cycle_index 2
  [ "$(durj_state_get last_tool)" = "yazi" ]
  [ "$(durj_state_get cycle_index)" = "2" ]
}

@test "clearing a key yields empty" {
  durj_state_set last_tool k9s
  durj_state_set last_tool ""
  [ "$(durj_state_get last_tool)" = "" ]
}

@test "corrupt state file falls back to defaults" {
  echo "not json{" > "$DURJ_STATE_FILE"
  [ "$(durj_state_get cycle_index)" = "0" ]
}

@test "concurrent writers do not lose updates" {
  # Looped: a single pair races non-deterministically and passed ~1 time in 25
  # even without a lock. Ten rounds makes the unlocked case reliably fail.
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    printf '{"last_tool":"","cycle_index":0}' > "$DURJ_STATE_FILE"
    bash -c "source '$DURJ_ROOT/lib/state.sh'; durj_state_set last_tool lazygit" &
    bash -c "source '$DURJ_ROOT/lib/state.sh'; durj_state_set cycle_index 7" &
    wait
    [ "$(durj_state_get last_tool)" = "lazygit" ]
    [ "$(durj_state_get cycle_index)" = "7" ]
  done
}

@test "state_set leaves no lock directory or temp file behind" {
  durj_state_set last_tool yazi
  run bash -c "ls -a '$(dirname "$DURJ_STATE_FILE")' | grep -E '\.lock|\.tmp\.'"
  [ "$status" -ne 0 ]
}

@test "state_set returns success even when rmdir fails" {
  # rmdir is the last statement; without an explicit `return 0` its failure
  # becomes the function's status, which kills callers running under `set -e`.
  # Overriding rmdir is the only way to exercise that path deterministically —
  # simply deleting the lock beforehand does not, since mkdir just recreates it.
  rmdir() { return 1; }
  run durj_state_set last_tool yazi
  [ "$status" -eq 0 ]
}

@test "state_set survives set -e in a calling script" {
  run bash -c "set -euo pipefail
    source '$DURJ_ROOT/lib/state.sh'
    export DURJ_STATE_FILE='$DURJ_STATE_FILE'
    durj_state_set last_tool lazygit
    durj_state_set cycle_index 3
    echo REACHED_END"
  [ "$status" -eq 0 ]
  [[ "$output" == *REACHED_END* ]]
}
