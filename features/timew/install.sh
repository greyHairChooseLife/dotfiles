#!/bin/bash
# Installs Timewarrior and links the helpers in bin/.
#
#   timew                    installed with pacman when missing
#   ~/.local/bin/tw-*        -> bin/*
#
# Pass --status to exit 0 when timew answers and every bin is linked.
set -euo pipefail

DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=../_lib.sh
. "$DIR/../_lib.sh"

have_timew() { command -v timew >/dev/null 2>&1; }

status() {
    have_timew || return 1
    status_bin "$DIR" || return 1
    timew export :day >/dev/null 2>&1
}

if [ "${1:-}" = "--status" ]; then
    status
    exit $?
fi

if ! have_timew; then
    if command -v pacman >/dev/null 2>&1; then
        sudo pacman -S --needed --noconfirm timew
    else
        echo "timew not found; install it with your package manager" >&2
        exit 1
    fi
fi

link_bin "$DIR"

cat <<'EOF'

Run `timew` once by hand before the first report, so it creates its database.

Then, in the aven TUI:

    z s   start or stop focus on the selected task (the ref becomes the tag)
    z S   stop whatever is running
    z n   open the running task, or the candidate screen when idle
    z r   open the candidate screen (active / todo / period)
    z R   open the global report
    z F   trim or extend the selected task's recorded time

From a shell:

    twn                 open the running task in aven
    twr                 the running task id, or "no running task"
    tw-report           today, this week, this month, all time
    tw-candidates todo  the todo list
EOF
