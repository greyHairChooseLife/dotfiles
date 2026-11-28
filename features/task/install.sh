#!/bin/bash
# Links the aven helpers and installs the backup timers.
#
#   ~/.local/bin/aven-backup      -> bin/aven-backup
#   ~/.config/systemd/user/*      -> systemd/* (user units)
#   timers                        enabled and started
#
# Pass --status to exit 0 when every bin is linked and both timers are enabled.
set -euo pipefail

DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=../_lib.sh
. "$DIR/../_lib.sh"

SYSTEMD_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
UNITS=(
    aven-backup-local.service
    aven-backup-local.timer
    aven-backup-offsite.service
    aven-backup-offsite.timer
)
TIMERS=(aven-backup-local.timer aven-backup-offsite.timer)

status() {
    status_bin "$DIR" || return 1
    local unit timer
    for unit in "${UNITS[@]}"; do
        is_link "$SYSTEMD_DIR/$unit" || return 1
    done
    for timer in "${TIMERS[@]}"; do
        systemctl --user is-enabled "$timer" >/dev/null 2>&1 || return 1
    done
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
systemctl --user enable --now "${TIMERS[@]}"
systemctl --user list-timers --no-pager "${TIMERS[@]}" 2>/dev/null | head -3 || true
