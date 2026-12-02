# herdr-revive shell hook for fish panes inside herdr-core (needs a revive build with `init fish`)
if status is-interactive; and set -q HC_TERMINAL_ID
    for f in (command -s herdr-revive) ~/.local/bin/herdr-revive ~/.cargo/bin/herdr-revive
        if test -x $f; $f --host core init fish 2>/dev/null | source; break; end
    end
end
