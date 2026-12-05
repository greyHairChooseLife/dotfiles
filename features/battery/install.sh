#!/bin/bash
# Links the battery notifier and installs its user timer.
#
#   ~/.local/bin/battery-notify  -> bin/battery-notify
#   ~/.config/systemd/user/*     -> systemd/* (user units)
#   battery-notify.timer         enabled and started
#
# The yellow and red colors come from the [battery-low] and [battery-critical]
# rules in dot-config/dunst/dunstrc.
# Pass --status to exit 0 when the bin is linked and the timer is enabled.
set -euo pipefail

DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=../_lib.sh
. "$DIR/../_lib.sh"

SYSTEMD_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
UNITS=(
    battery-notify.service
    battery-notify.timer
)
TIMER=battery-notify.timer

status() {
    status_bin "$DIR" || return 1
    local unit
    for unit in "${UNITS[@]}"; do
        is_link "$SYSTEMD_DIR/$unit" || return 1
    done
    systemctl --user is-enabled "$TIMER" >/dev/null 2>&1
}

if [ "${1:-}" = "--status" ]; then
    status
    exit $?
fi

link_bin "$DIR"

mkdir -p "$SYSTEMD_DIR"
for unit in "${UNITS[@]}"; do
    link "$DIR/systemd/$unit" "$SYSTEMD_DIR/$unit"
done

systemctl --user daemon-reload
systemctl --user enable --now "$TIMER"
systemctl --user list-timers --no-pager "$TIMER" 2>/dev/null | head -2 || true
