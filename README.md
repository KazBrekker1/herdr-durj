# Durj

**Durj** (دُرْج, Arabic: *a drawer*) — a persistent floating terminal for
[herdr](https://herdr.dev), one per pane.

Toggle a shell up over your workspace without giving it a pane. Hide it and it
keeps running — history, working directory, and any job still in flight. Come
back to the same pane later and it is exactly where you left it.

```
prefix+d   show the pane's terminal, or hide it if already showing
```

- **Hide** — `prefix+d`. The shell keeps running.
- **Exit** — `exit` or `Ctrl-D`. The shell ends, so the next toggle is fresh.

Each pane gets its own terminal, keyed on the pane id. Two panes side by side
have two independent shells; the same pane always returns to the same one.

## Requirements

- herdr ≥ 0.7.5 — popup pane placement
- `tmux`, `jq`

## Install

```bash
git clone https://github.com/KazBrekker1/herdr-durj
herdr plugin link ./herdr-durj
```

Bind a key in `~/.config/herdr/config.toml`:

```toml
[[keys.command]]
key = "prefix+d"
type = "plugin_action"
command = "kazbrekker1.durj.toggle"
description = "Durj: toggle terminal"
```

Then `herdr server reload-config`.

A prefix binding is deliberate: herdr intercepts it before both your window
manager and whatever is running inside the popup, so it cannot collide with
either. A global chord competes with everything.

## Appearance

**Your tmux config decides how it looks.** Durj sets only what it needs to
function and leaves the status bar, colours and window format alone, so Oh my
tmux, Catppuccin, or whatever you run applies to Durj terminals exactly as it
does everywhere else.

`DURJ_STATUS` changes that if you want:

| value | |
|---|---|
| `inherit` *(default)* | your tmux config decides |
| `minimal` | a plain bar with the cwd and how to exit |
| `off` | no status bar |

Whichever you pick, it is applied before any client attaches — the flicker on
open was tmux redrawing *after* attach, not the bar existing.

## Configuration

`DURJ_SHELL` overrides the shell, which otherwise follows `$SHELL`:

```toml
# in the [[panes]] entry of herdr-plugin.toml, or exported in your environment
DURJ_SHELL=/opt/homebrew/bin/fish
```

The terminal opens in the invoking pane's working directory.

## Known constraints

**One popup at a time.** herdr permits a single popup session-wide, and the
slot takes roughly 400ms to free after hiding. If another plugin's popup is
open, Durj reports `popup already open` rather than appearing silently.

**Rapid presses coalesce.** Overlapping toggles would thrash the single popup
slot, so a non-blocking lock drops extra presses rather than queueing them.
Key-repeat produces one action, not a flicker.

**Sessions persist until you exit them.** A hidden terminal is a live `tmux`
session named `hdurj_term_<hash>`. That is the point — but they accumulate one
per pane you have used, and a terminal outlives the pane it belonged to:

```bash
durj.sh prune     # reap terminals whose pane no longer exists
```

`prune` matches sessions to panes via a `@durj_pane` option set at creation,
since the session name is a one-way hash. It refuses to reap anything if herdr
reports no live panes, so a failed lookup is never read as "everything is
gone".

## Tests

```bash
brew install bats-core     # or: apt install bats / apk add bats
bats tests/
```

39 tests, with `tmux`, `herdr`, `git`, and `docker` stubbed on `PATH` so nothing
touches the real system.
