#!/bin/bash
# Removes the link and the timer this feature created.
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

systemctl --user disable --now "$TIMER" 2>/dev/null || true

for unit in "${UNITS[@]}"; do
    # systemctl disable already drops its own unit link.
    is_link "$SYSTEMD_DIR/$unit" || continue
    unlink "$SYSTEMD_DIR/$unit"
done

systemctl --user daemon-reload
unlink_bin "$DIR"
rm -f "${XDG_RUNTIME_DIR:-/tmp}/battery-notify.state"
