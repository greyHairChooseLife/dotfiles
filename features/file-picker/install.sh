#!/bin/bash
# Routes the XDG Desktop Portal FileChooser to yazi.
#   ~/.config/xdg-desktop-portal/portals.conf            -> portals.conf
#   ~/.config/xdg-desktop-portal-termfilechooser/config  -> termfilechooser.conf
#
# Requires the AUR package xdg-desktop-portal-termfilechooser
# (setup.d/install_pkgs.sh). Restarts both portal services to apply.
# Pass --status to exit 0 when the package and links are in place.
set -euo pipefail

DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
# shellcheck source=../_lib.sh
. "$DIR/../_lib.sh"

PORTAL_CONF="$HOME/.config/xdg-desktop-portal/portals.conf"
TFC_CONF="$HOME/.config/xdg-desktop-portal-termfilechooser/config"

has_pkg() { pacman -Qq xdg-desktop-portal-termfilechooser >/dev/null 2>&1; }

status() {
    has_pkg || return 1
    is_link "$PORTAL_CONF" || return 1
    is_link "$TFC_CONF" || return 1
}

if [ "${1:-}" = "--status" ]; then
    status
    exit $?
fi

if ! has_pkg; then
    echo "  ! xdg-desktop-portal-termfilechooser 패키지가 없다." >&2
    echo "    yay -S xdg-desktop-portal-termfilechooser" >&2
    exit 1
fi

mkdir -p "$(dirname "$PORTAL_CONF")" "$(dirname "$TFC_CONF")"
link "$DIR/portals.conf" "$PORTAL_CONF"
link "$DIR/termfilechooser.conf" "$TFC_CONF"
# termfilechooser reads its config at start; the portal reads portals.conf.
systemctl --user restart xdg-desktop-portal-termfilechooser.service
systemctl --user restart xdg-desktop-portal.service
