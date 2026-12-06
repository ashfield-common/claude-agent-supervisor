#!/bin/sh
# Does `claude-agents auth` switch back to an account used before, after
# hours away, with no new login? (issue #16, point 2)
#
# Runs in a scratch HOME, so it touches no running agent and no saved login
# of the host's own: the two logins in it are fresh ones, made once by hand:
#
#   export HOME=$HOME/switch-back-trial
#   sh trials/switch-back.sh setup        # then follow what it prints
#
# Then, unattended (about 2 x HOURS hours):
#
#   HOME=$HOME/switch-back-trial nohup sh trials/switch-back.sh run 6 &
#
# It prints one line per step and ends "PASS" or "FAIL: <step>". No token or
# account detail is printed: only the saved names trial-a and trial-b.
set -u
here=$(cd "$(dirname "$0")/.." && pwd)
agents="$here/claude-agents"
real=$(PATH=$(printf %s "$PATH" | sed "s|$HOME/bin:||") command -v claude) || {
    echo "FAIL: no claude on PATH"; exit 1; }
mkdir -p "$HOME/bin" "$HOME/.config/claude-agents" "$HOME/agents"
# Its own name, so `auth` doesn't count the host's running agents as busy.
ln -sf "$real" "$HOME/bin/trial-claude"
printf 'AGENTS_ROOT=%s\nAGENTS_CLAUDE=%s\n' "$HOME/agents" "$HOME/bin/trial-claude" \
    > "$HOME/.config/claude-agents/config.env"

works() {  # one short prompt on the live account, no login allowed
    out=$(cd "$HOME" && timeout 120 "$HOME/bin/trial-claude" -p "Reply with the word ok." 2>&1)
    # The whole reply must be "ok": an error ("token expired") must not pass.
    printf %s "$out" | tr -d '[:space:].!' | grep -qix ok
}
step() { echo "$(date -u +%Y-%m-%dT%H:%MZ) $*"; }

case "${1:-}" in
setup)
    echo "Log in to the first account (it is saved as trial-a):"
    python3 "$agents" auth trial-a || exit 1
    echo "Now the second account, a different one (saved as trial-b):"
    python3 "$agents" auth trial-b || exit 1
    python3 "$agents" auth
    ;;
run)
    hours=${2:-6}
    for pair in "trial-a trial-b" "trial-b trial-a"; do
        set -- $pair
        python3 "$agents" auth "$1" >/dev/null || { step "FAIL: auth $1"; exit 1; }
        works || { step "FAIL: $1 before the gap"; exit 1; }
        step "$1 works; moving to $2 for $hours h"
        python3 "$agents" auth "$2" >/dev/null || { step "FAIL: auth $2"; exit 1; }
        h=0
        while [ "$h" -lt "$hours" ]; do
            works || { step "FAIL: $2 during the gap"; exit 1; }
            sleep 3600; h=$((h + 1))
        done
        python3 "$agents" auth "$1" >/dev/null || { step "FAIL: auth back to $1"; exit 1; }
        works || { step "FAIL: $1 after $hours h away needs a login"; exit 1; }
        step "$1 works again after $hours h away"
    done
    step PASS
    ;;
*)
    echo "usage: sh trials/switch-back.sh setup | run [HOURS]"; exit 2 ;;
esac
