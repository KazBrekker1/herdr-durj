load helper

setup() { setup_durj; source "$DURJ_ROOT/lib/scope.sh"; }

@test "global scope returns a constant" {
  run durj_scope_path global /any/where
  [ "$status" -eq 0 ]
  [ "$output" = "GLOBAL" ]
}

@test "cwd scope resolves to the git root" {
  export DURJ_STUB_GIT_ROOT=/repo/root
  run durj_scope_path cwd /repo/root/sub/dir
  [ "$status" -eq 0 ]
  [ "$output" = "/repo/root" ]
}

@test "cwd scope falls back to literal cwd outside a repo" {
  unset DURJ_STUB_GIT_ROOT
  run durj_scope_path cwd /not/a/repo
  [ "$status" -eq 0 ]
  [ "$output" = "/not/a/repo" ]
}

@test "unknown scope fails" {
  run durj_scope_path bogus /tmp
  [ "$status" -ne 0 ]
}
