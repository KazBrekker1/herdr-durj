load helper

setup() { setup_durj; source "$DURJ_ROOT/lib/requires.sh"; }

@test "empty requires is always available" {
  run durj_tool_available yazi ""
  [ "$status" -eq 0 ]
}

@test "successful check is available" {
  export DURJ_STUB_DOCKER_RC=0
  run durj_tool_available lazydocker "docker info"
  [ "$status" -eq 0 ]
}

@test "failing check is unavailable" {
  export DURJ_STUB_DOCKER_RC=1
  run durj_tool_available lazydocker "docker info"
  [ "$status" -ne 0 ]
}

@test "hanging check times out and counts as unavailable" {
  export DURJ_STUB_DOCKER_HANG=1
  export DURJ_REQUIRES_TIMEOUT=1
  run durj_tool_available lazydocker "docker info"
  [ "$status" -ne 0 ]
}

@test "result is cached within ttl" {
  export DURJ_STUB_DOCKER_RC=0
  export DURJ_CACHE_TTL=60
  durj_tool_available lazydocker "docker info"
  : > "$DURJ_STUB_LOG"
  durj_tool_available lazydocker "docker info"
  run grep -c "docker info" "$DURJ_STUB_LOG"
  [ "$output" = "0" ]
}

@test "cache expires after ttl" {
  export DURJ_STUB_DOCKER_RC=0
  export DURJ_CACHE_TTL=0
  durj_tool_available lazydocker "docker info"
  : > "$DURJ_STUB_LOG"
  durj_tool_available lazydocker "docker info"
  grep -q "docker info" "$DURJ_STUB_LOG"
}

@test "corrupt cache never reports a failing tool as available" {
  # bash returns 0 for `return "<non-numeric>"` with no error, so an
  # unvalidated cache line would mark an unavailable tool available.
  export DURJ_STUB_DOCKER_RC=1
  export DURJ_CACHE_TTL=60
  mkdir -p "$DURJ_CACHE_DIR"
  for corrupt in "9999999999 xyz" "garbage" "" "9999999999"; do
    printf '%s\n' "$corrupt" > "$DURJ_CACHE_DIR/avail_lazydocker"
    run durj_tool_available lazydocker "docker info"
    [ "$status" -eq 1 ]
  done
}

@test "a well-formed cache entry is honoured in both directions" {
  export DURJ_CACHE_TTL=60
  mkdir -p "$DURJ_CACHE_DIR"
  now="$(date +%s)"

  printf '%s 1\n' "$now" > "$DURJ_CACHE_DIR/avail_lazydocker"
  export DURJ_STUB_DOCKER_RC=0          # would succeed if actually run
  run durj_tool_available lazydocker "docker info"
  [ "$status" -eq 1 ]                   # cached failure wins

  printf '%s 0\n' "$now" > "$DURJ_CACHE_DIR/avail_lazydocker"
  export DURJ_STUB_DOCKER_RC=1          # would fail if actually run
  run durj_tool_available lazydocker "docker info"
  [ "$status" -eq 0 ]                   # cached success wins
}

@test "corrupt cache with a CURRENT timestamp and non-numeric code" {
  # The other corruption fixtures are rejected by the stamp guards before the
  # rc guard is reached, so this case is what actually exercises it: a valid,
  # in-window timestamp paired with a non-numeric code. Without the rc guard
  # `return "xyz"` yields 0 and an unavailable tool is reported as available.
  export DURJ_STUB_DOCKER_RC=1
  export DURJ_CACHE_TTL=60
  mkdir -p "$DURJ_CACHE_DIR"
  printf '%s xyz\n' "$(date +%s)" > "$DURJ_CACHE_DIR/avail_lazydocker"
  run durj_tool_available lazydocker "docker info"
  [ "$status" -eq 1 ]
}

@test "timeout kills the whole process group, leaving nothing behind" {
  dur="43.$RANDOM$RANDOM"
  export DURJ_REQUIRES_TIMEOUT=1
  export DURJ_CACHE_TTL=0
  run durj_tool_available leaky "sleep $dur"
  [ "$status" -ne 0 ]
  sleep 0.5
  run pgrep -f "sleep $dur"
  [ "$status" -ne 0 ]
}
