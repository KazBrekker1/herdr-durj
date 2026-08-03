#!/usr/bin/env bash
# Resolve a tool's scope to a stable identity string.

durj_scope_path() {
  local scope="$1" cwd="$2" root
  case "$scope" in
    global)
      printf 'GLOBAL'
      ;;
    cwd)
      # `git -C` rather than a `cd` subshell: cd fails on a path that does not
      # exist, short-circuiting to the fallback and silently defeating git-root
      # normalisation. `git -C` fails cleanly instead, so the fallback is only
      # taken when there genuinely is no repo.
      if root="$(git -C "$cwd" rev-parse --show-toplevel 2>/dev/null)" && [ -n "$root" ]; then
        printf '%s' "$root"
      else
        printf '%s' "$cwd"
      fi
      ;;
    *)
      return 1
      ;;
  esac
}
