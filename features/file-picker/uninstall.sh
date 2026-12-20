#!/bin/bash
# Removes the portal FileChooser override and restarts xdg-desktop-portal.
set -euo pipefail

DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=../_lib.sh
. "$DIR/../_lib.sh"

PORTAL_CONF="$HOME/.config/xdg-desktop-portal/portals.conf"
TFC_CONF="$HOME/.config/xdg-desktop-portal-termfilechooser/config"

unlink "$PORTAL_CONF"
unlink "$TFC_CONF"
systemctl --user restart xdg-desktop-portal.service
