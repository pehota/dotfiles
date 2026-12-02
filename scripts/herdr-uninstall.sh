#!/usr/bin/env bash
# Removes what run_onchange_after_install-herdr.sh.tmpl installed. Never run automatically.
#
# Usage: herdr-uninstall.sh [--tui] [--revive] [--core] [--deps] [--all] [--purge] [--dry-run]
#   --tui      remove hc-tui
#   --revive   remove herdr-revive
#   --core     remove herdr-core (hc); hc-tui and herdr-revive need it, so they go too
#   --deps     remove only the packages recorded in ~/.local/state/herdr-setup/deps
#   --all      --core + --deps
#   --purge    also delete config and state data of the removed components
#   --dry-run  print every action, change nothing
# Env: HOME overrides the home directory (tests run it in a container).
# Exit: 0 ok, 1 usage error.
set -euo pipefail

BIN_DIR="$HOME/.local/bin"
DEPS_MANIFEST="$HOME/.local/state/herdr-setup/deps"
CARGO_CANDIDATES=("$HOME/.cargo/bin/cargo" /opt/homebrew/bin/cargo /usr/local/bin/cargo /usr/bin/cargo)

DRY_RUN=false
PURGE=false
DO_TUI=false
DO_REVIVE=false
DO_CORE=false
DO_DEPS=false

usage() {
    sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
}

run() {
    if $DRY_RUN; then
        echo "[dry-run] $*"
    else
        "$@"
    fi
}

remove_path() {
    if [ -e "$1" ] || [ -L "$1" ]; then
        run rm -rf "$1"
    else
        echo "already absent: $1"
    fi
}

find_cargo() {
    local candidate
    for candidate in "${CARGO_CANDIDATES[@]}"; do
        if [ -x "$candidate" ]; then
            echo "$candidate"
            return 0
        fi
    done
    return 1
}

parse_args() {
    [ "$#" -gt 0 ] || { usage; exit 1; }
    while [ "$#" -gt 0 ]; do
        case "$1" in
            --tui) DO_TUI=true ;;
            --revive) DO_REVIVE=true ;;
            --core) DO_CORE=true ;;
            --deps) DO_DEPS=true ;;
            --all) DO_CORE=true; DO_DEPS=true ;;
            --purge) PURGE=true ;;
            --dry-run) DRY_RUN=true ;;
            -h|--help) usage; exit 0 ;;
            *) echo "unknown flag: $1" >&2; usage; exit 1 ;;
        esac
        shift
    done
    if $DO_CORE; then
        echo "--core cascades: hc-tui and herdr-revive depend on core and are removed too."
        DO_TUI=true
        DO_REVIVE=true
    fi
}

remove_tui() {
    echo "== hc-tui"
    remove_path "$BIN_DIR/hc-tui"
    if $PURGE; then
        remove_path "$HOME/.local/state/hc-tui"
    fi
}

remove_revive() {
    echo "== herdr-revive"
    local cargo
    if [ -x "$HOME/.cargo/bin/herdr-revive" ] && cargo=$(find_cargo); then
        run "$cargo" uninstall herdr-revive
    else
        remove_path "$HOME/.cargo/bin/herdr-revive"
    fi
    if $PURGE; then
        remove_path "$HOME/.config/herdr-revive"
        remove_path "$HOME/.local/state/herdr-revive"
    fi
    echo "Note: the chezmoi-tracked ~/.config/herdr-revive/config.toml and"
    echo "  ~/.config/fish/conf.d/herdr-revive.fish return on the next chezmoi apply."
    echo "  For a permanent rollback remove them (and the install script) from the dotfiles repo."
}

# `hc server stop` exits 0 when no server runs (it does not start one, unlike `hc server status`).
# A failure aborts before anything is deleted.
stop_server() {
    [ -x "$BIN_DIR/hc" ] || return 0
    if ! run "$BIN_DIR/hc" server stop; then
        echo "hc server stop failed, nothing removed" >&2
        exit 1
    fi
}

remove_core() {
    echo "== herdr-core"
    remove_path "$BIN_DIR/hc"
    remove_path "$BIN_DIR/herdr-core"
    remove_path "$HOME/.local/share/herdr-core"
    if $PURGE; then
        remove_path "$HOME/.config/herdr-core"
        remove_path "$HOME/.local/state/herdr-core"
    fi
}

# Prints the installed packages that still need $1 (empty when none).
required_by() {
    if [ "$(uname)" = Darwin ]; then
        brew uses --installed "$1" | tr '\n' ' '
    else
        pacman -Qi "$1" | awk -F' *: *' '/^Required By/ { if ($2 != "None") print $2 }'
    fi
}

is_installed() {
    if [ "$(uname)" = Darwin ]; then
        brew list --formula "$1" >/dev/null 2>&1
    else
        pacman -Q "$1" >/dev/null 2>&1
    fi
}

remove_package() {
    if [ "$(uname)" = Darwin ]; then
        run brew uninstall "$1"
    else
        run sudo pacman -Rns --noconfirm "$1"
    fi
}

remove_deps() {
    echo "== deps"
    if [ ! -f "$DEPS_MANIFEST" ]; then
        echo "no deps manifest, nothing to remove"
        return 0
    fi
    local pkg users
    while IFS= read -r pkg; do
        [ -n "$pkg" ] || continue
        if ! is_installed "$pkg"; then
            echo "$pkg not installed, skipping"
            continue
        fi
        users=$(required_by "$pkg")
        if [ -n "${users// /}" ]; then
            echo "$pkg still required by: $users, skipping"
            continue
        fi
        remove_package "$pkg"
    done < "$DEPS_MANIFEST"
    remove_path "$DEPS_MANIFEST"
}

parse_args "$@"
# order: stop the server before any removal, dependants first, core after them, deps last
if $DO_CORE; then stop_server; fi
if $DO_TUI; then remove_tui; fi
if $DO_REVIVE; then remove_revive; fi
if $DO_CORE; then remove_core; fi
if $DO_DEPS; then remove_deps; fi
