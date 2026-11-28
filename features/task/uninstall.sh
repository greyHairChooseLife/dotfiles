#!/bin/bash
# Removes the links and timers this feature created.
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

systemctl --user disable --now "${TIMERS[@]}" 2>/dev/null || true

for unit in "${UNITS[@]}"; do
    [ -e "$SYSTEMD_DIR/$unit" ] || continue
    unlink "$SYSTEMD_DIR/$unit"
done

systemctl --user daemon-reload
unlink_bin "$DIR"
