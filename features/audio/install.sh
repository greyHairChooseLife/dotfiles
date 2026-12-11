#!/bin/bash
# Enables the PipeWire user units.
#   pipewire.socket, pipewire-pulse.socket, wireplumber.service -> enable --now
#
# Packages (pipewire, pipewire-pulse, pipewire-alsa, wireplumber, wiremix)
# come from setup.d/install_pkgs.sh.
# Pass --status to exit 0 when all three units are enabled.
set -euo pipefail

UNITS=(
    pipewire.socket
    pipewire-pulse.socket
    wireplumber.service
)

status() {
    local unit
    for unit in "${UNITS[@]}"; do
        systemctl --user is-enabled "$unit" >/dev/null 2>&1 || return 1
    done
}

if [ "${1:-}" = "--status" ]; then
    status
    exit $?
fi

systemctl --user enable --now "${UNITS[@]}"
systemctl --user is-active pipewire-pulse.socket wireplumber.service
