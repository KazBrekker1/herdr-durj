#!/usr/bin/env bash
# The user's working directory, as opposed to the process's.
#
# herdr runs plugin actions and panes with PWD set to the PLUGIN ROOT, not the
# directory the user is in. Verified against herdr 0.7.5:
#
#   action PWD       = /Users/.../herdr-durj              (the plugin repo)
#   focused_pane_cwd = /Users/.../coding/humain/some-repo (the user's cwd)
#
# Keying scope on $PWD would therefore resolve every cwd-scoped tool against
# the plugin's own repo — lazygit would open on herdr-durj from anywhere. The
# real directory arrives in HERDR_PLUGIN_CONTEXT_JSON.
#
# Falls back to workspace_cwd, then $PWD, so the function still behaves under
# direct CLI invocation and in tests where no context is injected.
durj_context_cwd() {
  local cwd=""
  if [ -n "${HERDR_PLUGIN_CONTEXT_JSON:-}" ]; then
    cwd="$(printf '%s' "$HERDR_PLUGIN_CONTEXT_JSON" \
           | jq -r '.focused_pane_cwd // .workspace_cwd // ""' 2>/dev/null || printf '')"
  fi
  [ -n "$cwd" ] && [ -d "$cwd" ] || cwd="$PWD"
  printf '%s' "$cwd"
}

# The id of the pane the drawer was invoked from, e.g. "wZ:p1".
#
# This is the drawer's identity: one persistent terminal per pane. Passed
# explicitly to the popup via --env DURJ_PANE, because a popup's own context
# cannot be relied upon to still name the invoking pane.
durj_context_pane_id() {
  local id=""
  if [ -n "${HERDR_PLUGIN_CONTEXT_JSON:-}" ]; then
    id="$(printf '%s' "$HERDR_PLUGIN_CONTEXT_JSON" \
          | jq -r '.focused_pane_id // ""' 2>/dev/null || printf '')"
  fi
  [ -n "$id" ] || id="local"
  printf '%s' "$id"
}
