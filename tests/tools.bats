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
