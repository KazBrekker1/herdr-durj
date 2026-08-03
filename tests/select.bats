load helper

setup() {
  setup_durj
  source "$DURJ_ROOT/lib/requires.sh"
  source "$DURJ_ROOT/lib/select.sh"
  export DURJ_CACHE_TTL=0
  TOOLS='[
    {"id":"lazygit","cmd":["lazygit"],"scope":"cwd","requires":"git rev-parse --git-dir"},
    {"id":"lazydocker","cmd":["lazydocker"],"scope":"global","requires":"docker info"},
    {"id":"yazi","cmd":["yazi"],"scope":"cwd","requires":""}
  ]'
}

@test "all available: next from 0 is 1" {
  export DURJ_STUB_GIT_ROOT=/r DURJ_STUB_DOCKER_RC=0
  run durj_next_index "$TOOLS" 0
  [ "$output" = "1" ]
}

@test "wraps past the end" {
  export DURJ_STUB_GIT_ROOT=/r DURJ_STUB_DOCKER_RC=0
  run durj_next_index "$TOOLS" 2
  [ "$output" = "0" ]
}

@test "skips an unavailable tool" {
  export DURJ_STUB_GIT_ROOT=/r DURJ_STUB_DOCKER_RC=1
  run durj_next_index "$TOOLS" 0
  [ "$output" = "2" ]
}

@test "non-git dir skips lazygit" {
  unset DURJ_STUB_GIT_ROOT
  export DURJ_STUB_DOCKER_RC=1
  run durj_next_index "$TOOLS" 2
  [ "$output" = "2" ]
}

@test "no tools available returns failure" {
  unset DURJ_STUB_GIT_ROOT
  export DURJ_STUB_DOCKER_RC=1
  TOOLS_NONE='[
    {"id":"lazygit","cmd":["lazygit"],"scope":"cwd","requires":"git rev-parse --git-dir"},
    {"id":"lazydocker","cmd":["lazydocker"],"scope":"global","requires":"docker info"}
  ]'
  run durj_next_index "$TOOLS_NONE" 0
  [ "$status" -ne 0 ]
}

@test "index of a known tool id" {
  run durj_index_of "$TOOLS" yazi
  [ "$output" = "2" ]
}

@test "index of an unknown tool id is 0" {
  run durj_index_of "$TOOLS" nope
  [ "$output" = "0" ]
}

@test "a guarded caller under set -e survives no-tools-available" {
  # Verified empirically: an UNGUARDED call kills the caller silently — no
  # message, exit 1. In the drawer that is prefix+d doing nothing at all.
  # This pins the contract that callers must guard.
  run bash -c "set -euo pipefail
    export PATH='$DURJ_ROOT/tests/stubs:\$PATH'
    export DURJ_CACHE_DIR='$BATS_TEST_TMPDIR/c' DURJ_CACHE_TTL=0 DURJ_STUB_DOCKER_RC=1
    unset DURJ_STUB_GIT_ROOT
    source '$DURJ_ROOT/lib/requires.sh'
    source '$DURJ_ROOT/lib/select.sh'
    T='[{\"id\":\"lazygit\",\"scope\":\"cwd\",\"requires\":\"git rev-parse --git-dir\"}]'
    next=\"\$(durj_next_index \"\$T\" 0)\" || echo HANDLED
    echo REACHED_END"
  [ "$status" -eq 0 ]
  [[ "$output" == *HANDLED* ]]
  [[ "$output" == *REACHED_END* ]]
}
