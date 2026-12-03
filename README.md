# dotfiles

Personal dotfiles for macOS and Arch Linux (omarchy), managed with [chezmoi](https://chezmoi.io).

## Quick start

```sh
sh -c "$(curl -fsLS get.chezmoi.io)" -- init --apply pehota
```

This will install chezmoi and apply the dotfiles in one step.

## What's included

| Config                | macOS | Linux |
| --------------------- | :---: | :---: |
| kitty                 |   ✓   |   ✓   |
| fish + fisher plugins |   ✓   |   ✓   |
| neovim (LazyVim)      |   ✓   |   ✓   |
| tmux + TPM            |   ✓   |   ✓   |
| alacritty             |   ✓   |       |
| zed                   |   ✓   |       |
| karabiner-elements    |   ✓   |       |
| raycast               |   ✓   |       |
| hyprland              |       |   ✓   |
| waybar                |       |   ✓   |
| mako                  |       |   ✓   |
| omarchy               |       |   ✓   |

## How it works

OS-specific logic is handled via chezmoi templates and `.chezmoiignore`. Package installation runs automatically on `chezmoi apply`:

- **macOS**: Homebrew formulas + casks
- **Arch Linux**: `yay` packages

Scripts that run automatically:

| Script                                            | When                                             |
| ------------------------------------------------- | ------------------------------------------------ |
| `run_once_before_install-homebrew.sh`             | Once, before apply (macOS only)                  |
| `run_onchange_after_install-packages.sh.tmpl`     | When `packages.yaml` changes                     |
| `run_onchange_after_install-fish-plugins.sh.tmpl` | When `fish_plugins` changes                      |
| `run_onchange_after_install-herdr.sh.tmpl`        | When the script changes (e.g. revive tag bump)   |
| `run_once_after_install-tpm.sh`                   | Once, clones TPM to `~/.config/tmux/plugins/tpm` |
| `run_once_after_omarchy-mac-setup.sh.tmpl`        | Once, on MacBooks running omarchy (Linux only)   |

## herdr-core

`run_onchange_after_install-herdr.sh.tmpl` installs the terminal-session stack on every host, including big-mac (which skips `run_onchange_after_install-packages.sh.tmpl`, so the script installs its own dependencies).

| Host                  | herdr-core (`hc`) | hc-tui | herdr-revive |
| --------------------- | :---------------: | :----: | :----------: |
| macOS                 |         ✓         |   ✓    |      ✓       |
| omarchy (Linux)       |         ✓         |   ✓    |      ✓       |
| big-mac (server only) |         ✓         |        |      ✓       |

- Each tool is installed only if missing; update core with `hc update`. herdr-revive is built with `cargo install --locked --git` at the pinned `REVIVE_TAG` and reinstalled when the installed version differs, so bumping the tag upgrades it.
- Missing dependencies (curl, git, rust, base-devel on Arch; Homebrew formulas on macOS) are installed and recorded in `~/.local/state/herdr-setup/deps`. Dependencies that already existed are never recorded. macOS needs the Xcode Command Line Tools for `cc`.
- herdr-revive autosaves the session (`~/.config/herdr-revive/config.toml`: `auto_save`, `auto_restore`, `allowed_programs`) and the fish hook `conf.d/herdr-revive.fish` loads its shell integration in interactive fish panes inside herdr-core.
- The hook file also puts `~/.cargo/bin` on fish's PATH (`fish_add_path -g`, outside the interactive guard), so `herdr-revive` resolves in every fish. The install script ends by running `fish -l -c 'command -s herdr-revive'` with a minimal `PATH=/usr/bin:/bin`, so only fish's own config can make it resolve. If the login fish cannot find herdr-revive, it exits 1 with the fix (`chezmoi apply ~/.config/fish/conf.d/herdr-revive.fish`). If fish is missing, it exits 1 asking you to install fish and re-run; it does not install fish itself.
- Autosave and auto-restore on fish panes need a herdr-revive build that has `init fish` (not in v0.3.1; proposal: https://github.com/cantona/herdr-revive/issues/2). With v0.3.1 the hook is a silent no-op. When upstream ships it, bump `REVIVE_TAG` to a new fish-capable tag (not v0.3.1, because `--version` cannot tell builds of one version apart).
- The install skips revive when the installed binary already reports the pinned version, so a locally built branch binary is kept.

### Reinstall

A fresh machine (`chezmoi init --apply`) runs the install script automatically, and so does any `chezmoi apply` after the script's content changes (e.g. a `REVIVE_TAG` bump). Chezmoi does not re-run it on the same machine just because the tools were removed. Re-run it by hand; it renders for the current host and skips whatever is already installed:

```sh
chezmoi execute-template < "$(chezmoi source-path)/run_onchange_after_install-herdr.sh.tmpl" | bash
```

### Uninstall

`scripts/herdr-uninstall.sh` is never run automatically. No flags prints usage.

```sh
bash "$(chezmoi source-path)/scripts/herdr-uninstall.sh" --dry-run --all   # from anywhere
scripts/herdr-uninstall.sh --dry-run --all   # show every action, change nothing
scripts/herdr-uninstall.sh --tui             # hc-tui only
scripts/herdr-uninstall.sh --revive --purge  # herdr-revive plus its config and state
scripts/herdr-uninstall.sh --all --purge     # core (+ tui, revive), recorded deps, all data
```

`--core` also removes hc-tui and herdr-revive (they need core) and stops the running hc server first; if the server cannot be stopped, the uninstall aborts before deleting anything. `--deps` removes only the packages in the deps manifest, and skips (and logs) any that another installed package still requires; the manifest is deleted afterwards. The tracked revive config and fish hook return on the next `chezmoi apply` (the install script does not re-run; see Reinstall); delete them and the install script from the repo for a permanent rollback.

Tests: `bash scripts/test-herdr-setup.sh render` (template per host, shellcheck) and `bash scripts/test-herdr-setup.sh container` (install and uninstall in Arch containers via podman, slow because revive is compiled).

## Claude Code

`~/.claude` holds the Claude Code rules (`MY_RULES.md`), profile and writing voice (`ME.md`, `ME_VOICE.md`).

The prompt nudges come from the `nudges` plugin in [pehota-plugins](https://github.com/pehota/claude-plugins), not from this repo. Install once per machine:

```
/plugin marketplace add pehota/claude-plugins
/plugin install nudges@pehota-plugins
```

`.chezmoiremove` deletes the old deployed copy (`~/.claude/nudges/`) on `chezmoi update`. If you registered the old manual hook, remove its `hooks.UserPromptSubmit` entry (command `bash ~/.claude/nudges/nudge.sh`) from `~/.claude/settings.json`, which chezmoi does not manage.

`skills/session-note/` writes Claude Code sessions into the Obsidian brain inbox as progress, learnings, bottlenecks and next steps: one session on "dump this", a whole day on "daily summary". A script gate (`scripts/note.sh`) blocks work identifiers and figures before anything is written. Behaviour, schema and gate rules: `~/.claude/skills/session-note/SKILL.md`. Tests: `bash ~/.claude/skills/session-note/tests/run.sh` (no LLM calls); `tests/scenario.sh` and `tests/e2e.sh` call Sonnet.

The daily run is a launchd job, managed only on a machine that has `~/Work/job/git` (`.chezmoiignore` checks for that folder, so no machine name is committed): `~/Library/LaunchAgents/local.claude.session-note-daily.plist` runs `scripts/daily.sh` at 23:00 and logs to `~/Library/Logs/session-note-daily.log`. After the first `chezmoi apply`, register it once:

```sh
launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/local.claude.session-note-daily.plist
```

After a plist change: `launchctl bootout gui/$(id -u)/local.claude.session-note-daily`, then the bootstrap again. On a machine without `~/Work/job/git`, set `SESSION_NOTE_WORK_ROOT` to an empty folder, or the gate fails loudly.

## Updating

```sh
chezmoi update
```
