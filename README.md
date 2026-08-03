# Durj

**Durj** (دُرْج, Arabic: *a drawer*) — a floating tool drawer for [herdr](https://herdr.dev).

Toggle a popup over your workspace and rotate between `lazygit`, `lazydocker`,
`yazi`, and `k9s` without ever taking a pane. Each tool keeps running in its own
tmux session between openings, so reopening is instant and `k9s` holds its
cluster connection.

```
prefix+d   open the drawer on the last-used tool  (press again to close)
prefix+f   next available tool
```

## Requirements

- herdr ≥ 0.7.5 — popup pane placement
- `tmux`, `yq` ≥ 4.30, `jq`

## Install

```bash
git clone https://github.com/KazBrekker1/herdr-durj
herdr plugin link ./herdr-durj
```

Bind the keys in `~/.config/herdr/config.toml`:

```toml
[[keys.command]]
key = "prefix+d"
type = "plugin_action"
command = "kazbrekker1.durj.toggle"
description = "Durj: toggle drawer"

[[keys.command]]
key = "prefix+f"
type = "plugin_action"
command = "kazbrekker1.durj.cycle"
description = "Durj: next tool"
```

Then `herdr server reload-config`.

Prefix-mode bindings are deliberate: herdr intercepts them before both your
window manager and the TUI inside the popup, so they cannot collide with
either. A global chord like `ctrl+alt+n` competes with everything.

## Closing the drawer

A herdr popup closes only when its command exits — there is no built-in
dismiss. In practice:

- **`prefix+d`** detaches the tmux client, so the popup closes and the tool
  keeps running for next time. This is the normal way out.
- **`q`** (or whatever the tool's own quit is) ends the tool, its session, and
  the popup together.

Avoid configuring a bare shell as a tool. A shell never exits on its own, so
the only way out is `exit`/`Ctrl-D` — easy to get stuck in if you forget.

## Configuration

Copy `config/tools.toml` into the plugin's config directory and edit it:

```bash
cp config/tools.toml "$(herdr plugin config-dir kazbrekker1.durj)/"
```

```toml
[[tool]]
id = "lazygit"
cmd = ["lazygit"]
scope = "cwd"                          # "cwd" or "global"
requires = "git rev-parse --git-dir"   # omit to always show
```

**`scope`** decides what a tool's tmux session is keyed on.

- `cwd` resolves to the **git root**, falling back to the literal directory
  outside a repo. Two panes anywhere in the same repo therefore share one
  session — open `lazygit` from `src/` or from the root and you get the same
  instance.
- `global` collapses to exactly one session per tool, no matter where you are.
  Right for `k9s` and `lazydocker`, which ignore the working directory.

**`requires`** is a shell command run *in the directory the tool will run in*.
A non-zero exit or a timeout (1s) removes that tool from the rotation. This is
what disables `lazygit` outside a git repo and `lazydocker` when Docker is
stopped. Results are cached for ~5s, keyed by directory, so cycling stays
instant without re-probing Docker on every keypress.

Adding a tool needs no manifest change — the drawer uses a single generic pane
and passes the tool through the environment at open time.

## Known constraints

**One popup at a time.** herdr permits a single popup session-wide. If another
plugin's popup is open (Hasr's picker, for instance), the drawer will report
`popup already open` rather than appearing. Close the other popup first.

## Tests

```bash
brew install bats-core
bats tests/
```

78 tests, with `tmux`, `herdr`, `git`, and `docker` stubbed on `PATH` so nothing
touches the real system. Several are pinned deliberately — the session-name
digest, the `requires` working directory, the `set -e` calling convention —
because changing them breaks behaviour in ways that are invisible until you are
staring at a drawer that silently does nothing.
