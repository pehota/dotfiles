# dotfiles

Personal dotfiles for macOS and Arch Linux (omarchy), managed with [chezmoi](https://chezmoi.io).

## Quick start

```sh
sh -c "$(curl -fsLS get.chezmoi.io)" -- init --apply pehota
```

This will install chezmoi and apply the dotfiles in one step.

## What's included

| Config                                          | macOS | Linux (omarchy) |
| ----------------------------------------------- | :---: | :-------------: |
| kitty                                           |   ✓   |        ✓        |
| fish + fisher plugins                           |   ✓   |        ✓        |
| neovim (LazyVim)                                |   ✓   |        ✓        |
| tmux + TPM                                      |   ✓   |        ✓        |
| zed                                             |   ✓   |                 |
| karabiner-elements                              |   ✓   |                 |
| hyprland (`~/.config/hypr/*.lua`)               |       |        ✓        |
| omarchy branding and post-update hook           |       |        ✓        |
| default terminal (`~/.config/xdg-terminals.list`) |     |        ✓        |
| git hooks (`~/.git_templates`)                  |       |        ✓        |

`2024-12-26.rayconfig` is a Raycast export: import it by hand in Raycast.

## How it works

OS-specific logic is handled via chezmoi templates and `.chezmoiignore`. Patterns in `.chezmoiignore` match target names (`.config/omarchy`), not source names (`dot_config/omarchy`).

Package lists live in `.chezmoidata/packages.yaml` and are installed by `chezmoi apply`:

- **macOS**: Homebrew formulas and casks
- **Arch Linux**: `yay` packages
- **big-mac** (server): only `eza fnm fzf`

Scripts run in this order. `before_` scripts run before any file is written, `after_` scripts after all files; within each group they run alphabetically by the name left after removing `run_`, `once_`, `onchange_`, `before_`, `after_` and `.tmpl`. Packages are a `before_` script so that every later script finds them.

| # | Script                                            | When                                                            |
| - | ------------------------------------------------- | --------------------------------------------------------------- |
| 1 | `run_once_before_install-homebrew.sh`             | Once (macOS only)                                               |
| 2 | `run_onchange_before_install-packages.sh.tmpl`    | When the package list changes                                   |
| 3 | `run_once_after_fix-fish-function-path.sh`        | Once                                                            |
| 4 | `run_onchange_after_install-fish-plugins.sh.tmpl` | When `fish_plugins` or the script changes; makes fish the login shell; fails if fish is missing |
| 5 | `run_onchange_after_install-herdr.sh.tmpl`        | When the script changes (e.g. revive tag bump)                  |
| 6 | `run_once_after_install-tpm.sh.tmpl`              | Once, clones TPM to `~/.config/tmux/plugins/tpm`                |
| 7 | `run_once_after_omarchy-mac-setup.sh.tmpl`        | Once, Linux on Apple hardware                                   |
| 8 | `run_once_after_remove-unwanted-packages.sh.tmpl` | Once, Linux: removes unused omarchy packages and web app launchers |
| 9 | `run_onchange_after_setup-linux-system.sh.tmpl`   | When the script changes, Linux except big-mac                   |

Script 7 runs `sudo ~/Downloads/omarchy-mac-setup.sh`: hardware settings only (`hid_apple` options, initramfs rebuild, Fn+Backspace hwdb entry). Keyboard layout, touchpad, bindings and window rules come from `~/.config/hypr/*.lua`.

Script 9 writes these files and enables (does not start) `home-lan-route` and `tailscaled`. It does not enable `sshd`, which would accept password logins by default; see the restore steps for SSH.

| File                                             | Hardware   | Purpose                                                     |
| ------------------------------------------------ | ---------- | ----------------------------------------------------------- |
| `/etc/systemd/system/home-lan-route.service`     | any        | Reach `192.168.178.0/24` directly, not through Tailscale    |
| `/etc/systemd/logind.conf.d/nosuspend.conf`      | Apple only | Ignore the lid switch                                       |

The omarchy hook `~/.config/omarchy/hooks/post-update` runs `chezmoi re-add` on the Hyprland configs after an omarchy update. It also lists `kitty.conf`, but that is not synced: its source is a template, which `re-add` skips, so copy kitty changes into `dot_config/kitty/kitty.conf.tmpl` by hand. Every path in it must be managed by chezmoi: one unmanaged path makes the whole `re-add` fail.

## Restoring an omarchy MacBook (MacBookPro12,1)

1. Install Omarchy 4.x and connect to the network.
2. Run the Quick start command. Enter the sudo and `chsh` passwords when asked. If a script fails, fix the cause and run `chezmoi apply` again.
3. Reboot. This activates the keyboard options, the `/etc` files and the enabled services.
4. Do the manual steps. None of these are in the repo:
   - `sudo tailscale up --ssh --accept-routes --operator=$USER` joins the tailnet, turns on Tailscale SSH, accepts subnet routes and lets your user run `tailscale` without sudo.
   - For OpenSSH: `omarchy-setup-security-sshd --gh-keys <github-username>`. It installs `openssh`, authorizes the keys of that GitHub account, turns off password and keyboard-interactive logins, enables and starts (or reloads) `sshd`, and, if `ufw` is installed, opens port 22 with rate limiting.
   - SSH port: the original machine's `sshd` listens on port **2222**, set by `Port 2222` in `/etc/ssh/sshd_config`. The repo does not restore that, and the setup command opens only port 22. To keep 2222, add the line, run `sudo systemctl restart sshd`, then `sudo ufw limit 2222/tcp`. Other firewall rules are not recorded here.
   - Bar layout and widgets: `~/.config/omarchy/shell.json` (holds locations, so not in this public repo).
   - Other private data: SSH keys, application logins, personal systemd user units and wallpapers.
   - Remote desktop (`wayvnc`): stays off until you restore or create its config, see below.

### wayvnc

`~/.config/hypr/autostart.lua` starts `wayvnc` at login on the Tailscale IP, port 5900, only if `~/.config/wayvnc/config` exists and sets `enable_auth=true`. The config and keys are private and not in this repo.

**Restore from your private backup (preferred).** Copy `config` back to `~/.config/wayvnc/config`, plus every key and certificate file it references (`private_key_file`, `certificate_file`, `rsa_private_key_file`) to the paths it names. Then run `chmod 600` on the config and each of those files. `wayvnc` stays off unless the restored config sets `enable_auth=true`. Log out and in to start it.

**Without a backup, create them from scratch:**

```sh
mkdir -p ~/.config/wayvnc && chmod 700 ~/.config/wayvnc && cd ~/.config/wayvnc
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:secp384r1 -sha384 -days 3650 -nodes \
  -keyout tls_key.pem -out tls_cert.pem -subj /CN=wayvnc
ssh-keygen -m pem -t rsa -N "" -f rsa_key.pem
touch config && chmod 600 config tls_key.pem rsa_key.pem
$EDITOR config
```

Contents of `config`:

```ini
use_relative_paths=true
enable_auth=true
username=<name>
password=<password>
private_key_file=tls_key.pem
certificate_file=tls_cert.pem
rsa_private_key_file=rsa_key.pem
```

`enable_auth=true` needs `password`, `private_key_file` and `certificate_file`; `username` and `rsa_private_key_file` are optional. A VNC client without these security types may need `relax_encryption` or `allow_broken_crypto`, which weaken the protection; read `man wayvnc` first. Log out and in to start it.

## herdr-core

`run_onchange_after_install-herdr.sh.tmpl` installs the terminal-session stack on every host, including big-mac (where the package script installs only `eza fnm fzf`, so this script installs its own dependencies).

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
