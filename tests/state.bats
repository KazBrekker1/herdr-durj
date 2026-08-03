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
