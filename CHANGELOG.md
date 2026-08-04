# Changelog

## 0.2.0 — 2026-08-04

### Changed — BREAKING

Durj is now a **persistent per-pane terminal**, not a tool drawer.

`prefix+d` shows the invoking pane's shell, or hides it if already showing.
Hiding detaches the tmux client so the shell keeps running; `exit` ends it so
the next toggle is fresh. Each pane gets its own terminal.

Removed: `tools.toml`, per-tool scopes, `requires` availability predicates, the
`cycle` action and its `prefix+f` binding, and the persisted `state.json` —
tmux is the state now.

### Added

- `durj prune` reaps terminals whose pane no longer exists.
- A minimal status line showing the working directory and how to exit.
  `DURJ_STATUS=off` for a bare shell.
- Failures surface as herdr notifications rather than only in `herdr plugin
  log`, which nobody reads.

## 0.1.0 — 2026-08-03

Initial version: a floating drawer rotating between `lazygit`, `lazydocker`,
`yazi` and `k9s`, with per-tool scopes and availability checks.
