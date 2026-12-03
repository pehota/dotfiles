#!/usr/bin/env bash
# Tests for the herdr install/uninstall scripts.
# Usage: test-herdr-setup.sh render|container
#   render     renders the install template per host, asserts content, runs shellcheck
#   container  runs install + uninstall inside Arch containers (podman) for big-mac and omarchy
# Needs: chezmoi, shellcheck; podman for container mode. Exit non-zero on any failed assert.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
TEMPLATE="$ROOT/run_onchange_after_install-herdr.sh.tmpl"
UNINSTALL="$ROOT/scripts/herdr-uninstall.sh"
FAILURES=0
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT

pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; FAILURES=$((FAILURES + 1)); }
check() { # check <description> <command...>
    local description=$1
    shift
    if "$@" >/dev/null 2>&1; then pass "$description"; else fail "$description"; fi
}

render() { # render <hostname> <os> -> stdout
    chezmoi execute-template --override-data "{\"chezmoi\":{\"hostname\":\"$1\",\"os\":\"$2\"}}" < "$TEMPLATE"
}

require_shellcheck() {
    command -v shellcheck >/dev/null 2>&1 || { echo "shellcheck missing: install it (brew install shellcheck)" >&2; exit 2; }
}

run_render() {
    require_shellcheck
    local host os rendered
    for spec in big-mac:linux omarchy:linux mac:darwin; do
        host=${spec%%:*}
        os=${spec##*:}
        rendered="$WORK/install-$host.sh"
        render "$host" "$os" > "$rendered"
        check "$host: shellcheck rendered install script" shellcheck -s bash "$rendered"
        if [ "$host" = big-mac ]; then
            check "$host: tui install disabled" grep -qx 'INSTALL_TUI=false' "$rendered"
        else
            check "$host: tui install enabled" grep -qx 'INSTALL_TUI=true' "$rendered"
        fi
        check "$host: darwin flag matches os" grep -qx "IS_DARWIN=$([ "$os" = darwin ] && echo true || echo false)" "$rendered"
    done
    check "shellcheck uninstall script" shellcheck "$UNINSTALL"
    check "shellcheck test script" shellcheck "$0"
    check "uninstall without flags exits 1" bash -c "! bash '$UNINSTALL'"
}

pick_platform() { # prints the podman platform+image that works
    local amd=docker.io/library/archlinux:latest
    if podman run --rm --platform linux/amd64 "$amd" true >/dev/null 2>&1; then
        echo "--platform linux/amd64 $amd"
    else
        echo "--platform linux/arm64 docker.io/menci/archlinuxarm:latest"
    fi
}

# Runs as the unprivileged user inside the container.
write_container_steps() {
    local host=$1
    cat > "$WORK/steps.sh" <<STEPS
set -uo pipefail
export HOME=/home/tester
FAILS=0
ok() { echo "PASS: $host: \$1"; }
no() { echo "FAIL: $host: \$1"; FAILS=\$((FAILS+1)); }
present() { [ -x "\$1" ] && ok "\$2" || no "\$2"; }
absent() { [ ! -e "\$1" ] && ok "\$2" || no "\$2"; }
mkdir -p \$HOME/.config/fish/conf.d
cp /work/herdr-revive.fish \$HOME/.config/fish/conf.d/herdr-revive.fish
bash /work/install-$host.sh || no "install script exits 0"
[ "\$(fish -l -c 'command -s herdr-revive' 2>/dev/null)" = "\$HOME/.cargo/bin/herdr-revive" ] && ok "login fish resolves herdr-revive in ~/.cargo/bin" || no "login fish resolves herdr-revive in ~/.cargo/bin"
present \$HOME/.local/bin/hc "hc installed"
present \$HOME/.cargo/bin/herdr-revive "herdr-revive installed"
if [ "$host" = big-mac ]; then absent \$HOME/.local/bin/hc-tui "hc-tui not installed"; else present \$HOME/.local/bin/hc-tui "hc-tui installed"; fi
[ -s \$HOME/.local/state/herdr-setup/deps ] && ok "deps manifest non-empty: \$(tr '\n' ' ' < \$HOME/.local/state/herdr-setup/deps)" || no "deps manifest non-empty"
cp \$HOME/.local/state/herdr-setup/deps /tmp/deps.before
bash /work/install-$host.sh >/dev/null 2>&1 && ok "second install run is idempotent" || no "second install run is idempotent"
[ "\$(sort \$HOME/.local/state/herdr-setup/deps | uniq -d | wc -l)" = 0 ] && ok "manifest has no duplicates" || no "manifest has no duplicates"
! grep -qx fish \$HOME/.local/state/herdr-setup/deps && ok "pre-existing fish not recorded" || no "pre-existing fish not recorded"
mv \$HOME/.config/fish/conf.d/herdr-revive.fish /tmp/herdr-revive.fish
err=\$(PATH="\$HOME/.cargo/bin:\$PATH" bash /work/install-$host.sh 2>&1 >/dev/null); status=\$?
mv /tmp/herdr-revive.fish \$HOME/.config/fish/conf.d/herdr-revive.fish
[ \$status != 0 ] && ok "install fails without the fish hook file" || no "install fails without the fish hook file"
grep -q "chezmoi apply ~/.config/fish/conf.d/herdr-revive.fish" <<< "\$err" && ok "failure message names the fix" || no "failure message names the fix"
if [ "$host" != big-mac ]; then
    bash /work/herdr-uninstall.sh --tui && absent \$HOME/.local/bin/hc-tui "uninstall --tui removes hc-tui" || no "uninstall --tui"
    present \$HOME/.local/bin/hc "hc kept after --tui"
fi
bash /work/herdr-uninstall.sh --revive && absent \$HOME/.cargo/bin/herdr-revive "uninstall --revive removes herdr-revive" || no "uninstall --revive"
! grep -qx curl \$HOME/.local/state/herdr-setup/deps && ok "pre-existing curl not recorded" || no "pre-existing curl not recorded"
grep -qx git /tmp/deps.before && grep -qx rust /tmp/deps.before || no "git and rust recorded"
sudo pacman -S --noconfirm git-lfs >/dev/null 2>&1 || no "install git-lfs (needs git)"
out=\$(bash /work/herdr-uninstall.sh --all --purge 2>&1); status=\$?
echo "\$out"
[ \$status = 0 ] && ok "uninstall --all --purge exits 0" || no "uninstall --all --purge exits 0"
grep -q "git still required by: git-lfs" <<< "\$out" && ok "still-required dep logged and skipped" || no "still-required dep logged and skipped"
absent \$HOME/.local/bin/hc "hc gone after --all"
absent \$HOME/.local/bin/herdr-core "herdr-core gone after --all"
absent \$HOME/.local/state/herdr-setup/deps "deps manifest gone"
pacman -Q git >/dev/null 2>&1 && ok "required dep git kept" || no "required dep git kept"
pacman -Q rust >/dev/null 2>&1 && no "unrequired dep rust removed" || ok "unrequired dep rust removed"
pacman -Q curl >/dev/null 2>&1 && ok "pre-existing curl still installed" || no "pre-existing curl still installed"
exit \$FAILS
STEPS
}

run_container() {
    command -v podman >/dev/null 2>&1 || { echo "podman missing" >&2; exit 2; }
    local platform_image host
    platform_image=$(pick_platform)
    echo "container image: $platform_image"
    for host in big-mac omarchy; do
        render "$host" linux > "$WORK/install-$host.sh"
        cp "$UNINSTALL" "$WORK/herdr-uninstall.sh"
        cp "$ROOT/dot_config/fish/conf.d/herdr-revive.fish" "$WORK/herdr-revive.fish"
        write_container_steps "$host"
        # shellcheck disable=SC2086 # platform_image is "--platform X image"
        if podman run --rm --hostname "$host" -v "$WORK:/work:ro" $platform_image bash -c '
            set -e
            sed -i "/^\[options\]/a DisableSandbox" /etc/pacman.conf  # seccomp is unusable under amd64 emulation
            pacman -Sy --noconfirm --needed sudo fish >/dev/null  # fish pre-exists: must not be recorded as a dep
            useradd -m tester
            echo "tester ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/tester
            su tester -c "bash /work/steps.sh"
        '; then pass "$host: container run"; else fail "$host: container run"; fi
    done
}

case "${1:-}" in
    render) run_render ;;
    container) run_container ;;
    *) echo "usage: $0 render|container" >&2; exit 2 ;;
esac
[ "$FAILURES" -eq 0 ] || { echo "$FAILURES failure(s)"; exit 1; }
echo "all passed"
