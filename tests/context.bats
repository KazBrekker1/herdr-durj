load helper

setup() { setup_durj; source "$DURJ_ROOT/lib/context.sh"; }

@test "falls back to PWD when no herdr context is present" {
  unset HERDR_PLUGIN_CONTEXT_JSON
  run durj_context_cwd
  [ "$output" = "$PWD" ]
}

@test "prefers focused_pane_cwd over PWD" {
  # This is the bug this file exists for: herdr runs actions with PWD set to
  # the PLUGIN ROOT, so keying scope on $PWD resolves every cwd-scoped tool
  # against the plugin's own repo instead of the user's directory.
  export HERDR_PLUGIN_CONTEXT_JSON="{\"focused_pane_cwd\":\"$BATS_TEST_TMPDIR\",\"workspace_cwd\":\"/tmp\"}"
  run durj_context_cwd
  [ "$output" = "$BATS_TEST_TMPDIR" ]
  [ "$output" != "$PWD" ]
}

@test "falls back to workspace_cwd when focused_pane_cwd is absent" {
  export HERDR_PLUGIN_CONTEXT_JSON="{\"workspace_cwd\":\"$BATS_TEST_TMPDIR\"}"
  run durj_context_cwd
  [ "$output" = "$BATS_TEST_TMPDIR" ]
}

@test "falls back to PWD when the context cwd does not exist" {
  export HERDR_PLUGIN_CONTEXT_JSON='{"focused_pane_cwd":"/no/such/dir"}'
  run durj_context_cwd
  [ "$output" = "$PWD" ]
}

@test "falls back to PWD on malformed context json" {
  export HERDR_PLUGIN_CONTEXT_JSON='not json{'
  run durj_context_cwd
  [ "$output" = "$PWD" ]
}

@test "pane id comes from the herdr context" {
  export HERDR_PLUGIN_CONTEXT_JSON='{"focused_pane_id":"wK:p7"}'
  run durj_context_pane_id
  [ "$output" = "wK:p7" ]
}

@test "pane id falls back when no context is present" {
  unset HERDR_PLUGIN_CONTEXT_JSON
  run durj_context_pane_id
  [ "$output" = "local" ]
}
