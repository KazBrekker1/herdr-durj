load helper

setup() { setup_durj; source "$DURJ_ROOT/lib/tools.sh"; }

@test "loads shipped defaults as json" {
  run durj_tools_json "$DURJ_ROOT/config/tools.toml"
  [ "$status" -eq 0 ]
  [ "$(echo "$output" | jq 'length')" -eq 4 ]
}

@test "ids are in declaration order" {
  run durj_tools_json "$DURJ_ROOT/config/tools.toml"
  [ "$(echo "$output" | jq -r '.[0].id')" = "lazygit" ]
  [ "$(echo "$output" | jq -r '.[3].id')" = "k9s" ]
}

@test "a tool without requires yields empty string" {
  run durj_tools_json "$DURJ_ROOT/config/tools.toml"
  [ "$(echo "$output" | jq -r '.[] | select(.id=="yazi") | .requires')" = "" ]
}

@test "user config overrides shipped defaults" {
  cat > "$BATS_TEST_TMPDIR/user.toml" <<'EOF'
[[tool]]
id = "btop"
cmd = ["btop"]
scope = "global"
EOF
  run durj_tools_json "$BATS_TEST_TMPDIR/user.toml"
  [ "$(echo "$output" | jq 'length')" -eq 1 ]
  [ "$(echo "$output" | jq -r '.[0].id')" = "btop" ]
}

@test "missing file fails" {
  run durj_tools_json "$BATS_TEST_TMPDIR/nope.toml"
  [ "$status" -ne 0 ]
}

@test "durj_tools_file falls back to shipped defaults when DURJ_CONFIG_DIR is unset" {
  unset DURJ_CONFIG_DIR
  run durj_tools_file
  [ "$output" = "$DURJ_ROOT/config/tools.toml" ]
}

@test "durj_tools_file falls back when the user config dir has no tools.toml" {
  export DURJ_CONFIG_DIR="$BATS_TEST_TMPDIR/no-such-dir"
  run durj_tools_file
  [ "$output" = "$DURJ_ROOT/config/tools.toml" ]
}

@test "durj_tools_file prefers user config when present" {
  export DURJ_CONFIG_DIR="$BATS_TEST_TMPDIR/config"
  mkdir -p "$DURJ_CONFIG_DIR"
  touch "$DURJ_CONFIG_DIR/tools.toml"
  run durj_tools_file
  [ "$output" = "$DURJ_CONFIG_DIR/tools.toml" ]
}
