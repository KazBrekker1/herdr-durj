load helper

setup() { setup_durj; source "$DURJ_ROOT/lib/session.sh"; }

@test "session name has the hdurj prefix and tool" {
  run durj_session_name lazygit /repo/root
  [ "$status" -eq 0 ]
  [[ "$output" == hdurj_lazygit_* ]]
}

@test "same tool and scope produce a stable name" {
  a="$(durj_session_name lazygit /repo/root)"
  b="$(durj_session_name lazygit /repo/root)"
  [ "$a" = "$b" ]
}

@test "different scopes produce different names" {
  a="$(durj_session_name lazygit /repo/one)"
  b="$(durj_session_name lazygit /repo/two)"
  [ "$a" != "$b" ]
}

@test "global scope collapses to one name per tool" {
  a="$(durj_session_name k9s GLOBAL)"
  b="$(durj_session_name k9s GLOBAL)"
  [ "$a" = "$b" ]
}

@test "name contains no path separators" {
  run durj_session_name yazi /deep/nested/path/with/segments
  [[ "$output" != */* ]]
}
