# Durj — design

**Date:** 2026-08-03
**Status:** approved, pending implementation plan
**Plugin id:** `kazbrekker1.durj`
**Repo:** `~/coding/personal/herdr-durj`

> **Durj** (دُرْج, Arabic: *a drawer*) — a floating tool drawer that toggles over your
> workspace and rotates between `lazygit`, `lazydocker`, `yazi`, and `k9s` without
> ever taking a pane.

Named to match [`Hasr`](https://github.com/KazBrekker1/herdr-hasr) (حصر, *a complete tally*): a short, concrete Arabic noun whose literal meaning is the function. `durj` is unregistered on npm and has no GitHub project of that name.

## Problem

Running `lazygit`, `lazydocker`, `yazi`, and `k9s` inside herdr currently costs a pane. herdr's own documented answer is a `type = "pane"` custom command, which opens a temporary pane and closes it when the command exits — it still consumes layout, and it discards the tool's state on every close.

What's wanted instead: a floating drawer that toggles over the workspace, rotates between tools, keeps each tool alive between openings, and never occupies a pane.

## Prior art

[`maro114510/herdr-toggle-popup`](https://github.com/maro114510/herdr-toggle-popup) solves the single-tool case: one keybinding toggles an overlay popup shell, tmux keeps the shell alive while hidden, and the popup auto-hides when you navigate away from its tab. Its issue #6 explicitly defers the two things this design needs — additional entrypoints (`lazygit`, `gh dash`, `yazi`) and a `switch` mode to move between entrypoint popups. This design implements those, with one deliberate divergence: **scope belongs to the tool, not the plugin.**

## Constraints discovered

- **Popup panes require a plugin.** `herdr plugin pane open` demands both `--plugin <ID>` and `--entrypoint <ID>`; the pane's command comes from a manifest `[[panes]]` block. There is no config-only path to a popup. A plugin is mandatory, not a preference.
- **`placement = "popup"` requires herdr ≥ 0.7.5.** Installed version is exactly 0.7.5.
- **Keybindings are not declared in the plugin manifest.** herdr does not read `[[keys.command]]` from a manifest (verified on 0.7.0 in the `hasr` manifest notes). Bindings go in `~/.config/herdr/config.toml` and require `herdr server reload-config`.
- **Actions cannot open panes implicitly.** An action must shell out to `"$HERDR_BIN_PATH" plugin pane open ...`.

## Decisions

| Decision | Choice | Rationale |
|---|---|---|
| Interaction | Toggle + cycle | Reopening the last-used tool is the common case; cycling handles the rest |
| Persistence | Everything persists, via tmux | Reopening is instant; `k9s` keeps its cluster connection |
| Scope | **Per-tool**, not per-plugin | `humain` is one workspace spanning 20+ repos across 5 panes — workspace scope would pin `lazygit` to one repo. `k9s`/`lazydocker` ignore cwd, so scoping them per-directory would spawn redundant sessions |
| Tool set | Curated defaults, user-configurable | Works out of the box, stays publishable |
| Availability | Per-tool `requires` predicate | Generalises the non-git case to Docker-stopped and no-kube-context, which are the same failure shape |
| Bindings | `prefix+d` toggle, `prefix+f` cycle | Prefix-mode is intercepted by herdr before both skhd and the inner TUI, so it cannot collide with either |

### Why not a global chord

The machine runs skhd with 43 bound chords, and `ctrl+alt+<letter>` is yabai's window-warp namespace (`ctrl+alt+h/j/k/l`). Any global chord competes with skhd, macOS, and the focused TUI's own keymap. A prefix sequence competes with none of them.

Prefix keys already taken (built-ins plus `hasr` on `prefix+t`): `? b c e g h j k l - n o p q r s t tab v w x z`. Free: `a d f i m u y`. This design consumes `d` and `f`, leaving `a i m u y`.

## Architecture

Four files. herdr owns popup chrome and focus restoration; tmux owns process lifetime; the shell layer owns only *which session to attach to*.

| File | Role |
|---|---|
| `herdr-plugin.toml` | One `placement = "popup"` pane per tool; `toggle` and `cycle` actions; `[[events]]` hook for auto-hide |
| `tools.toml` | Tool definitions in the plugin config dir, shipped with defaults, user-editable |
| `drawer.sh` | Resolve tool → check availability → resolve scope → attach/create tmux session → exec |
| `state.json` | Last-used tool, cycle index, and the open pane id |

### State contents

```json
{
  "last_tool": "lazygit",
  "cycle_index": 0,
  "open_pane_id": "p7"
}
```

`open_pane_id` is required because `herdr plugin pane close` takes a `<PANE_ID>` — it is the only handle on the live popup. It is written when a popup opens and cleared when one closes. Because it can go stale (the popup may be dismissed by herdr itself, or by the auto-hide hook), it is treated as a hint: every close path verifies the pane still exists before acting, and falls back to "no drawer open" if it doesn't.

No Go, no build step. Every mechanism is already proven in `hasr`: popup placement, actions invoking `$HERDR_BIN_PATH`, and `[[events]]` hooks on `pane.focused`.

### Tool configuration

```toml
[[tool]]
id = "lazygit"
cmd = ["lazygit"]
scope = "cwd"
requires = "git rev-parse --git-dir"

[[tool]]
id = "lazydocker"
cmd = ["lazydocker"]
scope = "global"
requires = "docker info"

[[tool]]
id = "yazi"
cmd = ["yazi"]
scope = "cwd"

[[tool]]
id = "k9s"
cmd = ["k9s"]
scope = "global"
requires = "kubectl config current-context"
```

A tool with no `requires` is always available.

## Flows

### Toggle (`prefix+d`)

1. If `open_pane_id` is set and that pane still exists → `herdr plugin pane close <id>`, clear the field, done.
2. Read `state.json` for the last-used tool; default to the first configured tool.
3. Run its `requires` check. If it fails, advance to the next available tool and record that as `last_tool`.
4. Resolve scope, derive the session name, `tmux new-session -A -s <name>`.
5. `herdr plugin pane open --plugin <id> --entrypoint <tool> --placement popup`, then store the returned pane id in `open_pane_id`.

The tmux session outlives the popup by design — closing the drawer closes the herdr pane, not the process inside it.

### Cycle (`prefix+f`)

Advance the index, **skipping tools whose `requires` fails**, wrapping at the end. Close the current popup, open the next. No-op when fewer than two tools are available.

### Scope resolution

```
scope = "cwd"    → git rev-parse --show-toplevel
                   └─ non-zero exit → fall back to literal $PWD
scope = "global" → fixed constant
```

This is what makes non-git directories work. `yazi` keys on the raw path and runs normally; `lazygit` is excluded separately by its `requires` check. Two independent mechanisms — the fallback never has to produce a git root it doesn't have.

Normalising to the repo root (not the raw cwd) means two panes anywhere in the same repo share one `lazygit` session, which is the intent.

### Session naming

```
hdurj_<tool>_<sha1(scope) truncated to 8>
```

Hashing keeps deep paths within tmux session-name limits and sidesteps `/` escaping. Global-scoped tools hash a constant, so they collapse to exactly one session each.

## Error handling

- **`requires` timeout.** `docker info` against a stopped Docker daemon can hang for seconds. Each check gets a 1-second timeout; a timeout counts as unavailable. This matters here because Docker is now routinely stopped when idle.
- **Availability cache.** Check results are cached ~5 seconds so cycling stays instant instead of re-probing Docker on every press.
- **No tools available.** No-op with a toast rather than an empty popup.
- **`tmux` missing.** Fail at action time with an explicit message.
- **Popup closed externally.** The next toggle reconciles against `tmux list-sessions` rather than trusting `state.json`.
- **Tool binary missing.** Treated as unavailable, same path as a failed `requires`.

## Testing

`bats`, with `tmux` and `herdr` stubbed via `PATH` shims. The logic worth testing is pure:

- Scope resolution: inside a repo root, inside a subdirectory of a repo, in a non-git directory
- Cycle skipping: all available, some unavailable, exactly one available, none available
- Session-name generation: stability, collision behaviour, global-scope collapsing
- State round-trip: last-used persistence, index wrapping
- `requires` timeout treated as unavailable

Mirrors how `hasr` is tested, in shell rather than Go.

## Validation spike (do first)

Confirm that **prefix-mode bindings still reach herdr while a popup pane holds focus**. The `hasr` manifest documents that keybinding behaviour is finicky and partly unverified, and everything above assumes `prefix+f` gets through from inside the drawer. ~20 lines: a stub plugin with one popup pane and one prefix-bound action that writes to a log.

If prefix mode does *not* reach herdr from inside a popup, the fallback is to bind cycle inside tmux — the popup already runs a tmux session, so tmux can own that chord and shell out to herdr. That changes the UX (three keystrokes) but not the architecture.

## Out of scope

- Go rewrite. The upgrade path is clean if shell stops being adequate: the manifest is unchanged, only `command` targets move.
- Upstreaming to `herdr-toggle-popup`. Worth revisiting once per-tool scope is proven in daily use — arguing from a working implementation beats arguing from a design opinion.
- Additional scopes (`tab`, `global` drawer-wide), `force_open` mode, and a picker UI. `hasr` already covers picker-style selection.
