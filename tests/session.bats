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

@test "hash is sha1 of the scope path, pinned against accidental change" {
  # Pinned deliberately: changing the digest renames every session and
  # orphans running tools. If this fails, it was a breaking change.
  run durj_session_name lazygit /repo/root
  [ "$output" = "hdurj_lazygit_00e8735e" ]
}

@test "sha1 helper falls back to sha1sum when shasum is absent" {
  # PATH is restricted to a directory containing ONLY sha1sum and cut, so
  # `command -v shasum` genuinely fails and the fallback branch is taken.
  stub_dir="$BATS_TEST_TMPDIR/nosha"
  mkdir -p "$stub_dir"
  ln -s /usr/bin/cut "$stub_dir/cut"
  printf '#!/bin/bash\nexec /usr/bin/shasum -a 1\n' > "$stub_dir/sha1sum"
  chmod +x "$stub_dir/sha1sum"

  run env PATH="$stub_dir" /bin/bash -c \
    "command -v shasum && exit 99; source '$DURJ_ROOT/lib/session.sh'; durj_session_name lazygit /repo/root"
  [ "$status" -eq 0 ]
  [ "$output" = "hdurj_lazygit_00e8735e" ]
}
