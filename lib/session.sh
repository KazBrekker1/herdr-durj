#!/usr/bin/env bash
# Derive a tmux session name from tool + scope identity.

durj_session_name() {
  local tool="$1" scope_path="$2" hash
  hash="$(printf '%s' "$scope_path" | shasum -a 1 | cut -c1-8)"
  printf 'hdurj_%s_%s' "$tool" "$hash"
}
