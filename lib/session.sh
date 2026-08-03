#!/usr/bin/env bash
# Derive a tmux session name from tool + scope identity.

# SHA-1 via whichever binary is present. macOS ships `shasum` (perl's
# Digest::SHA) but not `sha1sum`; most Linux ships `sha1sum` (GNU coreutils)
# and minimal images may lack perl entirely. Both emit the same digest, so
# session names are byte-identical either way — which matters, because a
# changed name would orphan every running tool.
durj_sha1() {
  if command -v shasum >/dev/null 2>&1; then
    shasum -a 1
  else
    sha1sum
  fi
}

durj_session_name() {
  local tool="$1" scope_path="$2" hash
  hash="$(printf '%s' "$scope_path" | durj_sha1 | cut -c1-8)"
  printf 'hdurj_%s_%s' "$tool" "$hash"
}
